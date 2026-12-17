# Android secure-session and playback bridge

The Android APK includes a Godot v2 plugin implemented in RetroRentalVault.java.
It encrypts the Plex token and selected server ID with an AES-GCM key held in
Android Keystore, and writes the ciphertext in Android's no-backup directory.
It never persists credentials on platforms without the Android bridge.

RetroRentalPlayer.java provides a fullscreen native VideoView with a custom
focusable overlay, title, seek timeline, rewind/skip, loading/buffering state and
explicit Exit playback. PlaybackMath.java provides bounded seek arithmetic and
time formatting; its standalone tests run in CI before the APK is compiled.
Plex tokens remain in HTTP headers, outside the visible player UI.

The GitHub Actions workflow installs the Godot 4.6 Android build template,
copies the three Java source files into its main source set under
com/svenblitz/retrorental/, and runs install_manifest.py before exporting. Do
not commit the generated Android template. The manifest and Godot export
package must use com.svenblitz.retrorental.

The permanent signing keystore is used for future updates. Changing to the new
application ID installs a separate app and requires one fresh Plex login and
cache download; the previous installation is not modified. Do not uninstall it
until the new app is verified and you are ready to reclaim that storage.
