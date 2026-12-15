import pathlib
import sys
p = pathlib.Path(sys.argv[1])
text = p.read_text(encoding="utf-8")
marker = 'android:name="org.godotengine.plugin.v2.RetroRentalVault"'
if marker not in text:
    if text.count("</application>") != 1:
        raise SystemExit("Expected exactly one application element")
    text = text.replace("</application>", '<meta-data android:name="org.godotengine.plugin.v2.RetroRentalVault" android:value="com.shawnmcdonald.retrorental.RetroRentalVault" />\n    </application>')
    p.write_text(text, encoding="utf-8")
