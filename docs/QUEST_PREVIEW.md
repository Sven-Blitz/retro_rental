# Retro Rental Quest preview

The Quest APK is an experimental second export of Retro Rental from the same repository. It uses the same Plex connection, store scenes, settings, search, and rental queue code. There is no second copy of the store to maintain. Quest has its own package ID and app data: sign into Plex separately; this is not cross-device settings or queue sync. The regular Android APK and release workflow do not change.

Point the right controller at the setup panel and press **A** or the **right trigger** to select. Once the store is ready, the app enters the walkable store automatically. Look around with the headset, walk with the left stick, snap-turn with the right stick, and point and press A or pull the right trigger to select a case or a station. The pointer turns gold over selectable items. Details open on the panel; closing them returns to VR. **B** goes back from setup, settings, and title/detail panels; when walking, it opens the panel, and from the manually opened panel it returns to the store. On the top-level app screen with no menu open, it recenters the panel. Start seated or standing in place and use the controllers instead of walking around the room.

The headset includes the shared Android v0.4.185 improvements: ticket-stub branding and customizable overhead banner, real storefront preparation progress, dedicated media library selection, compact audiobook genre shelves, square audio cases, and the two-column library picker with persistent Back and Save actions. Select a Plex music library as Music, Audiobooks or Off. Audio playback, movie playback and controller comfort still need physical-headset testing; phone background playback and embedded M4B chapter navigation are not implemented. The headset app, launcher, and saved data remain separate.

This is a headset test build, not a Meta Horizon Store release. It uses the preview workflow artifact from `quest-openxr-preview` and is intended for sideloading. A new preview may require reinstalling the Quest preview app; it does not overwrite the standard APK. Nothing here verifies performance, controller comfort, or native movie playback on a physical headset. The existing playback bridge is included; an immersive theater and in-headset playback still need device testing. No movie-download support is enabled for Quest.

## Build separation

The Quest workflow uses the 64-bit Quest export preset and temporarily changes the entry scene only in its isolated checkout. It runs the standard app smoke tests, media categories, offline and loading progress tests, plus Quest panel/rack ray tests and a startup test from the exported Quest resource pack before export. The standalone Android preset still uses the normal main scene and excludes the Quest overlay code.

## Preview checklist

- The Godot 4.6 editor and templates match. CI uses Java 17 and the Android SDK. The Quest build targets Android API 34 (minimum 32) and ships only ARM64 native libraries.
- The signed APK is inspected after Gradle has merged the manifests. The single launcher must be the exported, landscape Quest activity, with MAIN, LAUNCHER, and the Meta VR category in the same filter. The build also checks required head tracking, headset declarations, Plex networking and its native plugin, the OpenXR loader, and the Godot Quest entry scene.
- Uploads are limited to a debug-signed, installable preview after these checks pass. This is not Horizon Store certification. On the headset, verify launch into an immersive session, recentering, Touch controls, Plex sign-in and listing, and playback separately. Native video can still require Quest-specific work.

Reference: [Meta's immersive Android manifest requirements](https://developers.meta.com/vr/documentation/native/android/mobile-native-manifest/) and [Godot's Android XR deployment guide](https://docs.godotengine.org/en/4.6/tutorials/xr/deploying_to_android.html).

## Quest graphics quality

The High preset is the default. In the headset, press the left controller's **X** to cycle Performance, Balanced, High and Ultra, then fully restart the app to apply the saved preset. Press **Y** to toggle the FPS/estimated frame time, requested graphics settings, XR render target dimensions and approximate upgraded-cover texture memory overlay. Right-controller B handles Back and the menu/store toggle.

| Preset | MSAA | Requested XR scale | Anisotropic filtering | Nearby / close paths |
| --- | --- | --- | --- | --- |
| Performance | 2x | 1.0x | 4x | 16 / 0 |
| Balanced | 4x | 1.0x | 8x | 24 / 4 |
| High | 4x | 1.2x | 16x | 32 / 8 |
| Ultra | 4x | 1.3x | 16x | 32 / 12 |

The Quest export keeps Godot's Compatibility renderer and enables 4x MSAA at startup. OpenXR's native render target multiplier is set before initialization when available; if Android already initialized OpenXR, the root XR viewport requests bilinear render scaling instead. Actual headset resolution, multisampling and stable frame rate must be verified on hardware. If the High preset is too demanding, select Balanced or Performance and restart.

Plex cover requests on Quest now target 512 px width (768 px height for portrait artwork), with 768 px width for the closest covers and 1024 px width for a selected detail poster. Smaller originals are not artificially enlarged by Plex. Distant cases keep 192 px longest-edge fallback textures; an independent one-request streamer uses mipmapped, anisotropic textures and drops high-resolution GPU references as the player moves away. The versioned per-resolution disk cache preserves existing images for offline fallback, keeps server scope isolation, and refreshes tiers automatically online. Initial artwork preloading can take longer and will use more disk space. Quest download/decode concurrency is capped at 12 during preload, 8 during display, and 4 for normal background work to reduce memory pressure. Normal Android export and its settings are unchanged.

The headless Quest smoke test exercises the chamfer geometry and winding, cache variants, real decoded 768/1024 widths, and texture restoration after leaving a near shelf. It cannot measure headset GPU performance, rendering artifacts or VRC compliance.


## Store Design 2.0
The Quest preview includes Neighborhood Video, Video Superstore, Retro Neon and Millennium selectable from the shared Settings menu. Three-tier freestanding wire racks, four-tier wall racks, fitted podium signs, narrower front-to-back aisles, tilted cases and floating shelf guidance match the Android store. The headset graphics preset controls wire-mesh detail independently of the Android graphics setting; the existing XR MSAA, render scale, anisotropic filtering and nearby high-resolution artwork streaming are retained. B clears an active guide before opening the manual panel.

## Shared playback and privacy updates
This preview brings over the compact native playback controls, 2.5-second idle auto-hide and Back-to-dismiss behavior; a privacy-policy link and offline open-source notices are available in Settings, including before Plex sign-in. The native Plex player now requires HTTPS media connections and scopes Plex credentials to the selected origin on each network hop. The Quest graphics presets, XR controls, separate package and existing storefronts remain unchanged. The Demo Store is not included. Test the player and privacy link on the headset; the privacy address can also be opened on a phone or computer.
