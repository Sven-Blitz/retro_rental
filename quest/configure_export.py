"""Prepare only the disposable Quest CI checkout; never change the Android release."""
from pathlib import Path
import sys
import xml.etree.ElementTree as ET


def configure_project(run_number: int) -> None:
    path = Path("project.godot")
    project = path.read_text(encoding="utf-8")
    if project.count('run/main_scene="res://scenes/main.tscn"') != 1 or "[xr]" in project:
        raise SystemExit("Quest configuration expects an unmodified standard project")
    project = project.replace('run/main_scene="res://scenes/main.tscn"', 'run/main_scene="res://quest/launch.tscn"')
    project = project.replace('config/name="Retro Rental"', 'config/name="Retro Rental Quest Preview"')
    project += "\n[xr]\nopenxr/enabled=true\nopenxr/default_action_map=\"res://quest/actions.tres\"\n"
    path.write_text(project, encoding="utf-8")
    path = Path("export_presets.cfg")
    regular, quest = path.read_text(encoding="utf-8").split("[preset.1]", maxsplit=1)
    # The dedicated manifest alias is the only visible launcher for this APK.
    quest = quest.replace("package/show_in_app_library=true", "package/show_in_app_library=false")
    quest = quest.replace("package/show_as_launcher_app=true", "package/show_as_launcher_app=false")
    quest = quest.replace("version/code=121", f"version/code={run_number}")
    quest = quest.replace('version/name="0.4.0"', f'version/name="0.4.{run_number}-quest"')
    path.write_text(regular + "[preset.1]" + quest, encoding="utf-8")


def configure_manifest(path: Path) -> None:
    ns = "{http://schemas.android.com/apk/res/android}"
    for prefix, uri in (("android", ns[1:-1]), ("tools", "http://schemas.android.com/tools")):
        ET.register_namespace(prefix, uri)
    tree = ET.parse(path)
    manifest = tree.getroot()
    app = manifest.find("application")
    if app is None:
        raise SystemExit("Android template did not declare an application")
    # The exporter's debug/release overlay regenerates .GodotAppLauncher's
    # filters. A dedicated alias survives the merge and starts the same activity.
    aliases = {entry.get(ns + "name"): entry for entry in app.findall("activity-alias")}
    alias = aliases.get(".RetroRentalQuestLauncher")
    if alias is None:
        alias = aliases.get(".GodotAppLauncher")
        if alias is None or alias.get(ns + "targetActivity") != ".GodotApp":
            raise SystemExit("Expected stock Godot launcher alias targeting GodotApp")
        alias.set(ns + "name", ".RetroRentalQuestLauncher")
    main_filters = [
        rule for rule in alias.findall("intent-filter")
        if any(action.get(ns + "name") == "android.intent.action.MAIN"
               for action in rule.findall("action"))
    ]
    if len(main_filters) != 1:
        raise SystemExit("Expected one Quest launcher intent filter with MAIN")
    intent = main_filters[0]
    categories = {node.get(ns + "name") for node in intent.findall("category")}
    for name in ("android.intent.category.LAUNCHER", "com.oculus.intent.category.VR"):
        if name not in categories:
            ET.SubElement(intent, "category", {ns + "name": name})
    if not any(x.get(ns + "name") == "android.hardware.vr.headtracking" for x in manifest.findall("uses-feature")):
        manifest.insert(0, ET.Element("uses-feature", {ns + "name": "android.hardware.vr.headtracking",
                                                      ns + "version": "1", ns + "required": "true"}))
    tree.write(path, encoding="utf-8", xml_declaration=True)


if sys.argv[1] == "project":
    configure_project(int(sys.argv[2]))
elif sys.argv[1] == "manifest":
    configure_manifest(Path(sys.argv[2]))
else:
    raise SystemExit("Expected project RUN_NUMBER or manifest MANIFEST_FILE")
