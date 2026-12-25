"""Check the compiled Quest APK against the sideload preview contract."""
import sys
from pathlib import Path
from xml.etree import ElementTree as ET
from zipfile import ZipFile

NS = "{http://schemas.android.com/apk/res/android}"
APP_ID = "com.svenblitz.retrorental.quest"
ACTIVITY = APP_ID + ".QuestActivity"
VR = "com.oculus.intent.category.VR"
MAIN = "android.intent.action.MAIN"
LAUNCHER = "android.intent.category.LAUNCHER"


def categories(element):
    for intent in element.findall("intent-filter"):
        if any(node.get(NS + "name") == MAIN for node in intent.findall("action")):
            yield {node.get(NS + "name") for node in intent.findall("category")}


def manifest_issues(root):
    issues = []
    app = root.find("application")
    if app is None:
        return ["Manifest has no application"]
    components = app.findall("activity") + app.findall("activity-alias")
    launchers = [node for node in components if any(LAUNCHER in c for c in categories(node))]
    if len(launchers) != 1 or launchers[0].tag != "activity" or launchers[0].get(NS + "name") != ACTIVITY:
        issues.append("Expected one launcher and it must be the real QuestActivity")
    else:
        entry = launchers[0]
        if not any({VR, LAUNCHER} <= tags for tags in categories(entry)):
            issues.append("MAIN, LAUNCHER and the VR category must share one intent filter")
        # apkanalyzer emits decimal integers for compiled enum attributes.
        # Verify both representations without accepting any other enum value.
        for prop, expected in {
            "exported": {"true"}, "enabled": {"true"},
            "launchMode": {"singleTask", "2"}, "screenOrientation": {"landscape", "0"},
            "resizeableActivity": {"false"},
        }.items():
            actual = entry.get(NS + prop, "true" if prop == "enabled" else "")
            if actual not in expected:
                issues.append(f"QuestActivity {prop} has unexpected value {actual!r}")
    if any("android.intent.category.HOME" in c for node in components for c in categories(node)):
        issues.append("Retro Rental must not register as a system HOME launcher")
    features = {node.get(NS + "name"): node for node in root.findall("uses-feature")}
    headtracking = features.get("android.hardware.vr.headtracking")
    if headtracking is None or headtracking.get(NS + "required") != "true" or headtracking.get(NS + "version") != "1":
        issues.append("Required version 1 VR headtracking is missing")
    permissions = {node.get(NS + "name") for node in root.findall("uses-permission")}
    for name in ("android.permission.INTERNET", "android.permission.ACCESS_NETWORK_STATE"):
        if name not in permissions:
            issues.append(f"Missing {name}")
    metadata = {node.get(NS + "name"): node.get(NS + "value") for node in app.findall("meta-data")}
    for name, value in {
        "com.oculus.supportedDevices": "quest2|questpro|quest3|quest3s",
        "org.godotengine.plugin.v2.RetroRentalVault": "com.svenblitz.retrorental.RetroRentalVault",
    }.items():
        if metadata.get(name) != value:
            issues.append(f"Missing or incorrect {name}")
    if root.get("package") != APP_ID:
        issues.append("Quest preview must have an isolated application ID")
    sdk = root.find("uses-sdk")
    if sdk is None or sdk.get(NS + "minSdkVersion") != "32" or sdk.get(NS + "targetSdkVersion") != "34":
        issues.append("Expected Quest Android min SDK 32 and target SDK 34")
    return issues


def main():
    apk, manifest, badging = map(Path, sys.argv[1:])
    issues = manifest_issues(ET.parse(manifest).getroot())
    if "application-label:'Retro Rental Quest Preview'" not in badging.read_text().splitlines():
        issues.append("Incorrect Quest preview app label")
    with ZipFile(apk) as archive:
        names = set(archive.namelist())
        abis = {name.split("/")[1] for name in names if name.startswith("lib/") and name.endswith(".so")}
        if abis != {"arm64-v8a"}:
            issues.append(f"Expected only ARM64 native libraries, found {sorted(abis)}")
        for lib in ("libgodot_android.so", "libopenxr_loader.so"):
            if "lib/arm64-v8a/" + lib not in names:
                issues.append(f"Missing ARM64 {lib}")
        if "assets/_cl_" not in names or b"--xr_mode_openxr" not in archive.read("assets/_cl_"):
            issues.append("Missing Godot's runtime OpenXR launch flag")
        if not any(path in names for path in ("assets/scripts/library_selection.gdc", "assets/scripts/library_selection.gd")):
            issues.append("Missing packaged shared media library selector")
        if "assets/project.binary" not in names or b"res://quest/launch.tscn" not in archive.read("assets/project.binary"):
            issues.append("Packaged Godot project does not use the Quest entry scene")
    for issue in issues:
        print(f"::error::{issue}")
    if issues:
        raise SystemExit(1)
    print("RETRO_RENTAL_QUEST_APK_OK")


if __name__ == "__main__":
    main()
