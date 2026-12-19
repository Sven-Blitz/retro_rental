# Retro Rental

A standalone Android and Android TV Plex client built with Godot and
Media3. Browse your library in a walkable rental store or a 2D directory.
No WebView, Halcyon, or separate application server is needed.

## Current milestone: Phase 4 release preparation

For signed non-debuggable APKs, secure key setup, GitHub Actions Secrets,
and an upgrade that preserves existing beta data, see [Android release builds](ANDROID_RELEASE.md).
The stable release branch is `main`. Start new feature branches from `main`.

**[Download the latest signed APK directly](https://github.com/Sven-Blitz/retro_rental/releases/latest/download/retro-rental.apk)** — no ZIP extraction. [Previous versions](https://github.com/Sven-Blitz/retro_rental/releases). Only verified release builds are published; debug builds remain Actions artifacts.

### Phase 3 beta baseline

**Phase 3 feature work is complete.** The tested sideload baseline is
[signed Android Build #120](https://github.com/Sven-Blitz/retro_rental/actions/runs/50238247712#artifacts)
on `phase-2-plex`. It is still a debug beta, not a store release.

- Search at **Find a Movie** or **Checkout → Find a title** to get walking
  directions to a shelf. Individual detail screens do not offer directions.
- Use the rental queue, Continue Watching, recommendations, or the 2D
  directory. The queue is per device, Plex account, and server.
- Watch Plex-supplied trailers on supported movie and TV-series detail
  screens. There is no trailer TV in the lobby.
- Switch between accessible Plex servers and look for the connected name on
  the lobby's `<server name> Rentals` banner.
- Choose two store colors independently in **Settings → Appearance**. For
  sharper shelf box fronts, **Graphics & performance → Shelf texture
  resolution** offers an opt-in **140 px** setting without larger downloads.

Download and extract the artifact, then install the APK as an update over an
existing build signed with the same key. The APK includes 32-bit ARM, 64-bit
ARM, and x86_64. On Shield, press Back while walking to reach the title menu,
then open Settings with the remote.

See the [Phase 3 test checklist](PHASE3_TESTING.md) and [validation
record](VALIDATION.md). The release workflow reuses the existing permanent GitHub signing secret by default; release APK and device validation are required before public distribution.

## Store movement (phase-2-plex)

- **Phone/tablet:** hold and drag the left virtual joystick to walk or strafe.
  Drag the right side of the screen to look around, or tap it to browse the
  rack at the center crosshair. Select, Previous/Next and Back are also
  available in the touch toolbar; the arrows navigate cases when browsing.
- **Android TV remote:** hold Up/Down to walk or Left/Right to turn. Use
  Select to browse a rack/open a title, and Back to return to walking.
- **Game controller:** left stick walks/strafes, right stick looks; the D-pad
  walks/turns or navigates cases, A selects, B goes back, and shoulder
  buttons jump to adjacent racks in the full store.
- On non-touch input the touch toolbar is hidden. Switch back by touching
  the screen. Movement stops when released, when a menu opens, or when
  the app loses focus.

## Interactive lobby displays and title details (phase-2-plex)

- New Releases shows recently added Plex movies, and Staff Picks prioritizes
  audience ratings (then title), avoiding the same picks when possible. Each
  shallow double-sided stand shows up to ten movies, five on each face.
  Both promotional headers and the Checkout sign have opaque backing and
  readable, outward-facing lettering on both sides.
- Aim the center crosshair at a display case, then Select/A or tap to open
  its title. A gold outline indicates the selected case; Back returns to the lobby.
- Featured cases use the same cached covers as the catalog. Movie, series and
  season detail pages show the cover, synopsis, metadata and background art;
  episodes retain thumbnail-only artwork. Missing backgrounds are optional.

## Visual polish (phase-2-plex)

- The engine-rendered storefront, title screen and loading stages share one
  navy, cream and gold theme. Diagnostics are hidden by default; use Show
  diagnostics in the menu to enable the existing FPS and cache readouts.
- Maple shelf surfaces, carpet, vinyl entry tiles, textured ceiling and
  tapered rack end panels use small, shared original procedural textures.
- The store uses department accent colors, readable signage and batched
  contact shadows; no additional Plex artwork requests or realtime shadow
  maps are needed. Shelf art defaults to 128 pixels with mipmaps; the optional 140 px\n  setting takes effect on a full store reload.
- Touch, TV remote and controller navigation, automatic store preparation,
  Plex session storage and APK signing are unchanged.

## Native playback (phase-2-plex)

- The Android player uses Media3/ExoPlayer (pinned to 1.6.1 for the current
  Android toolchain), retaining Retro Rental's own fullscreen controls instead
  of the platform MediaController popup. Seek with the timeline (TV D-pad changes
  the focused timeline in ten-second increments), rewind ten seconds, skip
  thirty seconds, play/pause, or select **Exit playback**.
- Tap the video or press a D-pad direction/Select to reveal the controls.
  They hide after five seconds of uninterrupted playing; paused, loading
  and error states keep controls available. Back, controller B or Exit
  playback dismiss the player and return to the title details.
- Media keys and controller Start toggle playback, shoulder buttons skip,
  and controller A activates a focused button.
- Audio and subtitle menus list compatible tracks reported by Media3. Audio
  can be returned to automatic selection; subtitles default to Off and can
  be enabled or switched during playback. Embedded subtitles and available
  Plex external text subtitles (SRT, WebVTT, SSA/ASS) are supported by the
  direct-play pipeline when compatible with the file/device.
- During playback, choose Subtitles and Find subtitles online (or Find more
  subtitles online). Choose a language and matching release through Plex's
  OpenSubtitles integration. The player pauses while searching, then attaches
  the confirmed track and reloads at the same playback position. No separate
  subtitle account is required; provider and match availability vary.
- Title details provide separate Resume and Watch / Start from beginning
  actions. A private per-account/server/title device checkpoint is saved
  every two seconds during playback, and synchronously on Back, Exit, pause,
  and normal Android app backgrounding/closure, supplementing Plex timeline
  updates every ten seconds. Plex's empty offset cannot erase a recent local
  checkpoint merely because the same session stopped. Actual completion clears
  the local checkpoint. Trailers and multi-part files do not write whole-item
  progress. A force-stop or abrupt process kill may lose the last interval.
  No extra media cache, server-side transcoding or forced watched flag is
  added. Codec and track compatibility still depend on the device.

## Device settings (phase-2-plex)

- Open Settings from the title menu, the store's touch toolbar, or controller
  Start / remote Menu (when available). TV remotes without a Menu key can
  use Back while walking to reach the title menu.
- Performance: render 3D at 75% scale and hide baked rack contact shadows.
  Balanced: original 100% store appearance. Quality: 125% supersampling
  with contact shadows, for devices with spare GPU capacity. 2D menus and
  Plex artwork downloads are unchanged.
- Limit the app to 30/60/120 FPS or use the original display default.
  Set walking and look sensitivity independently (slow, normal or fast).
- Save & return applies preferences immediately, without rebuilding the
  store. Cancel/Back discards the draft; Reset defaults restores the
  original options after saving. Preferences are stored per installation,
  separate from Plex session and artwork data.

## Artwork loading (phase-2-plex)

- Up to 50 concurrent artwork workers at startup. Three transient network
  failures within five seconds reduce the limit by 20%, at most once every
  two seconds, down to 10. After a quiet period and 30 successful network
  requests, the limit can increase by five, up to 50. Cache hits do not
  trigger recovery.
- Transient failures retry automatically after 1, 2 and 4 seconds. Permanent
  HTTP errors and cache write failures are reported without automatic retries.
  Progress counts each asset once, after success or final failure.
- The loading screen reports active workers, retry attempts, recoveries,
  pending retries, unresolved assets and failure categories. The final
  summary is also available through the diagnostics overlay and runtime log.
- Store cover preparation stays at 45 workers, and background loading at 8.
  The store opens automatically when preparation finishes successfully.

## Original setup and device installation

The repository creation steps below are for starting a separate copy, not for
installing an existing beta APK.

### 1. Create a separate GitHub repository

1. Extract this archive to a new folder, for example `D:\Projects\retro-rental`.
   Enable Windows Explorer **View > Show > Hidden items** so `.github` is visible.
2. On GitHub choose **New repository**, name it `retro-rental`, and choose Private.
   Do not initialize a README, license, or .gitignore; these files are supplied.
3. Open PowerShell in the extracted folder containing `project.godot`:

```powershell
git init -b main
git add .
git commit -m "Add Retro Rental Phase 1 Godot Android baseline"
git remote add origin https://github.com/YOUR_USERNAME/retro-rental.git
git push -u origin main
```

Replace YOUR_USERNAME. Authenticate to GitHub when prompted. These commands target
the new repository only. If `git` is unavailable, install Git for Windows first.
Alternatively upload all files through GitHub, preserving `.github/workflows/android.yml`.

### 2. Build the first APK (no local Android toolchain required)

1. Open the repository **Actions** tab; enable Actions if GitHub requests it.
2. Select the Android APK workflow and the run for your commit. On the active
   `main` branch, pushes and manual runs default to release; debug is optional.
   Pull requests run debug checks and do not publish.
3. Wait for all steps to pass. For release builds, use the direct APK link above.
4. Debug builds and diagnostics are available as Actions artifacts. Also retain the logs,
   SHA256SUMS.txt and apk-info.txt for diagnosis.
5. If anything fails, inspect the first failing step and share its log.

CI pins Godot **4.6 stable**, its matching templates, Java 17, API 35 and build-tools
35.0.1. This is a reproducible starting version, not a claim that it is the newest
Godot patch. Change editor and templates together when upgrading. The built-in
Android APK template is used in Phase 1, so Gradle/NDK compilation is not required.
Later Kotlin/Media3 integration will switch to a Gradle build with a Godot Android
plugin; no replacement MainActivity.java is needed now.

### 3. Install on the Shield TV Pro (2019)

1. Install Android SDK Platform-Tools on Windows and open PowerShell in its folder.
2. On Shield: **Settings > Device Preferences > About**, select **Build** seven
   times. Open **Developer options**, enable **Network debugging**. Menu wording
   can vary by Shield software version. Note the Shield IP address shown there.
3. On the same home network, use the address below, replacing SHIELD_IP:

```powershell
.\adb.exe connect SHIELD_IP:5555
.\adb.exe devices
.\adb.exe install -r "C:\path\to\retro-rental-debug.apk"
.\adb.exe shell monkey -p com.svenblitz.retrorental -c android.intent.category.LEANBACK_LAUNCHER 1
```

Accept the debugging authorization on the TV. Confirm the Shield is listed as
`device`, rather than `unauthorized`, before installing. If network debugging
shows a different port, use the displayed port. Launch Retro Rental from Apps too.
Disable network debugging when finished.

### 4. Install on an Android phone

The current beta APK includes ARM64, 32-bit ARM (armeabi-v7a), and x86_64.
Fire TV devices must run Android-based Fire OS to install this APK. For an x86_64 emulator,
start an Android Virtual Device with an x86_64 system image, then drag the APK
onto the running emulator or use adb install. Emulator behavior and performance
are not a substitute for testing on physical devices. Enable developer options and USB debugging, connect
by USB, authorize your PC, then run:

```powershell
.\adb.exe devices
.\adb.exe -s PHONE_SERIAL install -r "C:\path\to\retro-rental-debug.apk"
```

Use the serial shown by `adb devices`. When multiple devices are connected, also
add `-s SHIELD_SERIAL` to Shield install and shell commands. On the phone, open
Retro Rental from the app drawer. It should stay in landscape.

### 5. Phase 1 acceptance checklist

- [ ] GitHub Actions passes import, startup, APK export, signature and TV checks.
- [ ] Shield launches from its TV Apps screen, showing a 3D room and colored cases.
- [ ] Diagnostics reports `gl_compatibility`, a GPU name, FPS and viewport size.
- [ ] Remote Up/Down moves button focus; Select activates the focused button.
- [ ] Test selection changes the message; diagnostics can be hidden and shown.
- [ ] Back focuses Exit; Select on Exit closes the application.
- [ ] Phone renders in landscape and all three buttons respond to taps.
- [ ] Home then reopen works; repeated launch/exit does not crash.
- [ ] Run on Shield for five minutes; record typical FPS and display resolution.

Viewport/window diagnostics are the current render surface sizes, not a promise
of HDMI output resolution or movie decode resolution. FPS is a sampled engine
value; this tiny scene is not a performance prediction for the finished store.
4K Media3 playback will have its own surface and capability checks in Phase 5.

### 6. Edit locally on Windows (optional for first APK)

1. Download the **standard, non-.NET Godot 4.6 stable Windows x86_64** editor from
   https://godotengine.org/download/archive/4.6-stable/ .
2. In Project Manager choose **Import**, select `project.godot`, open, press F6/F5.
3. Use arrows, Enter and Esc to check the menu. No Android SDK is needed for this.
4. For local Android export, install matching **4.6 stable export templates** via
   **Editor > Manage Export Templates**, OpenJDK 17 and Android SDK. Follow
   https://docs.godotengine.org/en/4.6/tutorials/export/exporting_for_android.html .
5. In **Editor Settings > Export > Android**, set Java SDK Path and Android SDK
   Path. In **Project > Export**, use the supplied Android preset; export with
   **Export With Debug** checked. Leave Compatibility selected in project settings.
6. Commit/push edits to main to build another APK automatically.

The Phase 2 workflow now uses the permanent private signing keystore stored in
the repository Actions secret `RETRO_RENTAL_KEYSTORE_BASE64`. The Android
version code increases with each new Actions run, and CI verifies the APK
signature against that keystore. Keep the keystore backed up privately.

The current Android package ID is `com.svenblitz.retrorental`. This is a new
application identity: Android installs it alongside earlier builds that used
the previous package ID. Sign in to Plex and populate the cache once in the
new installation. Device settings and the encrypted Plex session from the old
installation cannot be transferred automatically. After confirming the new app
works, uninstall the old one if desired to reclaim its storage. The new package
continues using the same permanent signing keystore for future updates.

When switching from a previous disposable-key APK, a one-time uninstall may
be necessary; this deletes the old local Plex connection and artwork. After
installing a permanently signed APK, use Android Update (or `adb install -r`) for
each later build. Do not uninstall between those updates. Never commit keys or
Plex tokens. This APK is for sideload testing, not Play Store release.

## Troubleshooting evidence

```powershell
.\adb.exe -s DEVICE_SERIAL logcat -c
# Launch the app and reproduce the issue, then capture:
.\adb.exe -s DEVICE_SERIAL logcat -d > retro-rental-logcat.txt
```

Share the failing workflow log or logcat and a photo of diagnostics. Logs can
contain device information; review before sharing.

## After Phase 3

Keep checking device-specific regressions on the beta. Follow [the release guide](ANDROID_RELEASE.md) for signing setup, signed upgrade testing and distribution.
