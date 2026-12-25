# Retro Rental Quest preview

The Quest APK is an experimental second export of Retro Rental from the same repository. It uses the same Plex connection, store scenes, settings, search, and rental queue code. There is no second copy of the store to maintain. Quest has its own package ID and app data: sign into Plex separately; this is not cross-device settings or queue sync. The regular Android APK and release workflow do not change.

Use the right controller and trigger to select on the setup panel. Once the store is ready, the app enters the walkable store automatically. Look around with the headset, walk with the left stick, snap-turn with the right stick, and point and pull the right trigger to select a case or a station. The pointer turns gold over selectable items. Details open on the panel; closing them returns to VR. **B** toggles the panel and the walkable store once the store is ready. Start seated or standing in place and use the controllers instead of walking around the room.

The headset includes the shared Android v0.4.185 improvements: ticket-stub branding and customizable overhead banner, real storefront preparation progress, dedicated media library selection, compact audiobook genre shelves, square audio cases, and the two-column library picker with persistent Back and Save actions. Select a Plex music library as Music, Audiobooks or Off. Audio playback, movie playback and controller comfort still need physical-headset testing; phone background playback and embedded M4B chapter navigation are not implemented. The headset app, launcher, and saved data remain separate.

This is a headset test build, not a Meta Horizon Store release. It uses the preview workflow artifact from `quest-openxr-preview` and is intended for sideloading. A new preview may require reinstalling the Quest preview app; it does not overwrite the standard APK. Nothing here verifies performance, controller comfort, or native movie playback on a physical headset. The existing playback bridge is included; an immersive theater and in-headset playback still need device testing. No movie-download support is enabled for Quest.

## Build separation

The Quest workflow uses the 64-bit Quest export preset and temporarily changes the entry scene only in its isolated checkout. It runs the standard app smoke tests, media categories, offline and loading progress tests, plus Quest panel/rack ray tests and a startup test from the exported Quest resource pack before export. The standalone Android preset still uses the normal main scene and excludes the Quest overlay code.

## Preview checklist

- The Godot 4.6 editor and templates match. CI uses Java 17 and the Android SDK. The Quest build targets Android API 34 (minimum 32) and ships only ARM64 native libraries.
- The signed APK is inspected after Gradle has merged the manifests. The single launcher must be the exported, landscape Quest activity, with MAIN, LAUNCHER, and the Meta VR category in the same filter. The build also checks required head tracking, headset declarations, Plex networking and its native plugin, the OpenXR loader, and the Godot Quest entry scene.
- Uploads are limited to a debug-signed, installable preview after these checks pass. This is not Horizon Store certification. On the headset, verify launch into an immersive session, recentering, Touch controls, Plex sign-in and listing, and playback separately. Native video can still require Quest-specific work.

Reference: [Meta's immersive Android manifest requirements](https://developers.meta.com/vr/documentation/native/android/mobile-native-manifest/) and [Godot's Android XR deployment guide](https://docs.godotengine.org/en/4.6/tutorials/xr/deploying_to_android.html).
