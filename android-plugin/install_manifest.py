import pathlib
import sys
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
    p.write_text(text, encoding="utf-8")
