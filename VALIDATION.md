# Validation record

Source configuration and file structure were inspected during preparation.
The Godot exporter property names and Java/SDK requirements were checked against
the official Godot 4.6 documentation.

Not executed here: Godot import, GDScript parsing, headless startup, Android APK
export, signature inspection, or device launch. Godot/Android tools are not
installed in the preparation environment and shell network downloads are blocked.
No prebuilt APK is included. Do not interpret this starter as device validated.

The included workflow performs import, fails on logged engine errors, runs the
main scene with a smoke-test flag, requires its success marker, exports a debug
APK and checks signature, ARM64 and TV launcher metadata. Device acceptance is
tracked in README.md. CI success cannot verify GPU rendering or remote mappings.
