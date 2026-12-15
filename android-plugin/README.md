# Android secure-session bridge

The Android APK includes a Godot v2 plugin implemented in RetroRentalVault.java.
It encrypts the Plex token and selected server ID with an AES-GCM key held in
Android Keystore, and writes the ciphertext in Android's no-backup directory.
It never persists credentials on platforms without the Android bridge.

The GitHub Actions workflow installs the Godot 4.6 Android build template, copies
the Java source into its main source set, and runs install_manifest.py on the
template's main AndroidManifest.xml before exporting. To export locally with
Godot, install the matching Android build template first and perform those same
two steps before exporting. Do not commit the generated Android build template.

A CI debug build currently uses a fresh signing key per run. Android may require
uninstalling the previous build; uninstalling removes its Keystore key, saved
session, and other app data. Session restoration should be tested by closing and
reopening the same installation, not by uninstalling or installing a different
signed build.
