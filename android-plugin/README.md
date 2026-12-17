# Android secure-session and playback bridge

The Godot v2 plugin in RetroRentalVault.java encrypts the Plex token and selected
server ID with an AES-GCM key held in Android Keystore; credentials are written
only as ciphertext in Android's no-backup directory.

RetroRentalPlayer.java uses Media3/ExoPlayer with the existing custom fullscreen
controls, audio and subtitle track selection, and a resume chooser based on live
metadata and a private per-account/server local checkpoint saved by
LocalPlaybackBookmark. PlaybackRequest validates same-server media paths, supported external
text subtitles, and the whole-item resume descriptor. PlexPlaybackProgress sends
best-effort ordered timeline updates off the UI thread, never putting a token in
the URL. PlaybackMath and standalone JVM tests cover bounded seek/resume values
and timeline paths. Trailers and multipart media do not update whole-item
progress. Server-side transcoding is not implemented.

CI installs the Godot 4.6 Android build template, copies the five Java source
files into com/svenblitz/retrorental/, installs the plugin manifest entry, and
injects pinned Media3 dependencies with install_player_dependencies.py. Do not
commit the generated Android template. The manifest and Godot export package
remain com.svenblitz.retrorental, with the same permanent signing keystore.
