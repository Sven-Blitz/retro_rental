# Validation record

## Phase 3 beta baseline

[Build #120](https://github.com/Sven-Blitz/retro_rental/actions/runs/50238247712#artifacts)
passed the Godot 4.6 headless import and startup suite, native playback helper
tests, Android export, APK signature and TV launcher checks. The APK contains
`arm64-v8a`, `armeabi-v7a`, and `x86_64`.

The startup suite covers shared Plex server selection with fixtures, catalog
navigation and direction cues, checkout and queue behavior, the server name
banner, palette preferences, soundtrack behavior, and artwork retries. The
140 px setting was also checked by loading the same cached JPEG at 128,
140 and 192 px and verifying the rendered texture sizes and unchanged cache.

Automated checks do not validate playback against a live shared server,
Plex trailer availability, performance, or remote behavior on every model.
Keep those checks on the [device test checklist](PHASE3_TESTING.md). This is
not app-store certification.
