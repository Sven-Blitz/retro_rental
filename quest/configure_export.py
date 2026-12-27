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
    # Configure default anti-aliasing before any XR render buffers are created.
    project = project.replace("anti_aliasing/quality/msaa_3d=0",
                              "anti_aliasing/quality/msaa_3d=2\ntextures/default_filters/anisotropic_filtering_level=4")
    project += "\n[xr]\nopenxr/enabled=true\nopenxr/default_action_map=\"res://quest/actions.tres\"\n"
    path.write_text(project, encoding="utf-8")
    path = Path("export_presets.cfg")
    regular, quest = path.read_text(encoding="utf-8").split("[preset.1]", maxsplit=1)
    # The dedicated immersive activity is the only visible launcher for this APK.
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
    # Godot writes a higher-priority manifest for its stock activities.
    # Use an actual, dedicated subclass for the Quest launcher, not an alias.
    source = next((item for item in app.findall("activity")
                   if item.get(ns + "name") == ".GodotApp"), None)
    if source is None:
        raise SystemExit("Expected the Godot 4.6 Android activity template")
    name = "com.svenblitz.retrorental.quest.QuestActivity"
    activity = next((item for item in app.findall("activity")
                     if item.get(ns + "name") == name), None)
    if activity is None:
        attrs = dict(source.attrib)
        attrs.update({ns + "name": name, ns + "exported": "true",
                      ns + "launchMode": "singleTask", ns + "screenOrientation": "landscape",
                      ns + "resizeableActivity": "false"})
        activity = ET.SubElement(app, "activity", attrs)
        intent = ET.SubElement(activity, "intent-filter")
        ET.SubElement(intent, "action", {ns + "name": "android.intent.action.MAIN"})
        for category in ("android.intent.category.LAUNCHER", "com.oculus.intent.category.VR"):
            ET.SubElement(intent, "category", {ns + "name": category})
    if not any(node.get(ns + "name") == "com.oculus.supportedDevices"
               for node in app.findall("meta-data")):
        ET.SubElement(app, "meta-data", {ns + "name": "com.oculus.supportedDevices",
                                       ns + "value": "quest2|questpro|quest3|quest3s"})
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
