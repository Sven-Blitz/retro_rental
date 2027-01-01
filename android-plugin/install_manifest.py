import pathlib
import re
import shutil
import sys
import xml.etree.ElementTree as ET
p = pathlib.Path(sys.argv[1])
text = p.read_text(encoding="utf-8")
marker = 'android:name="org.godotengine.plugin.v2.RetroRentalVault"'
plugin_value = 'android:value="com.svenblitz.retrorental.RetroRentalVault"'
if marker in text and plugin_value not in text:
    raise SystemExit("Existing Retro Rental plugin entry does not match the current package; reinstall the template.")
if marker not in text:
    if text.count("</application>") != 1:
        raise SystemExit("Expected exactly one application element")
    text = text.replace("</application>", '<meta-data android:name="org.godotengine.plugin.v2.RetroRentalVault" android:value="com.svenblitz.retrorental.RetroRentalVault" />\n    </application>')
# Android TV eligibility requires explicit optional touchscreen and Leanback.
# Also remove Google's implied faketouch requirement for D-pad-only TVs.
# Keep the same artifact eligible for phones/tablets.
android = "{http://schemas.android.com/apk/res/android}"
features = (
    "android.hardware.touchscreen",
    "android.hardware.faketouch",
    "android.software.leanback",
)
root = ET.fromstring(text)
additions = []
for name in features:
    existing_features = [n for n in root.findall("uses-feature")
                         if n.get(android + "name") == name]
    if not existing_features:
        additions.append(f'    <uses-feature android:name="{name}" android:required="false" />\n')
    elif len(existing_features) != 1 or existing_features[0].get(android + "required") != "false":
        raise SystemExit(f"Unexpected required or duplicate Android TV feature: {name}")
if additions:
    if text.count("    <application") != 1:
        raise SystemExit("Expected exactly one application element")
    text = text.replace("    <application", "".join(additions) + "\n    <application", 1)
# Godot generates a separate export manifest; Gradle merges this base
# application attribute into the APK without changing the mobile icon.
banner = '@drawable/retro_rentals_tv_banner'
application = list(re.finditer(r'<application\b[^>]*>', text))
if len(application) != 1:
    raise SystemExit("Expected exactly one application start tag")
opening = application[0]
existing = re.search(r'android:banner\s*=\s*["\']([^"\']+)["\']', opening.group())
if existing and existing.group(1) != banner:
    raise SystemExit("Existing application banner does not match Retro Rentals")
if not existing:
    offset = opening.start() + len("<application")
    text = text[:offset] + f' android:banner="{banner}"' + text[offset:]
resource_dir = p.parent / 'res' / 'drawable-xhdpi'
resource_dir.mkdir(parents=True, exist_ok=True)
filename = 'retro_rentals_tv_banner.png'
shutil.copyfile(pathlib.Path(__file__).with_name(filename), resource_dir / filename)
p.write_text(text, encoding="utf-8")
