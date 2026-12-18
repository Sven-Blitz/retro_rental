# Retro Rental — playback and device regression checks

Install the latest signed APK as an update, without uninstalling the existing
com.svenblitz.retrorental installation. No signing or package ID changes are
intended. Back out of the 3D store to access Continue Watching and Manage Plex &
storage. Settings are also available from the store's settings control.

## Test matrix

- Upgrade: existing Plex session, cache, artwork, and bookmarks survive.
- Phone: touch movement, selection, detail cards, resume, rotate/look controls.
- Shield TV: remote/D-pad, controller, focus navigation, back and settings.
- Movies: start, seek, exit, reopen, resume, close app while playing, relaunch.
- Episodes: browse seasons, thumbnails, previous/next, natural end and autoplay,
  including crossing seasons; make sure autoplay never crosses to another show.
- Continue Watching: Plex entries and local incomplete titles; confirm
  progress updates and watched status after finishing a title.
- Audio/subtitles: embedded or external streams; online search from playback;
  preferred languages and subtitle size/color/position. Test markers on titles
  where Plex supplies intro/credits markers.
- Quality: original/direct first, explicit 1080p/720p/480p HLS, fallback on
  direct error, position preserved, playback stop releases transcode. Check
  Plex Dashboard for the actual stream mode. Transcode support is experimental.
- Formats: H.264, HEVC, 4K/HDR, stereo, multichannel, receiver/passthrough.
  Hardware and server compatibility are not guaranteed.
- Settings: change and cancel, persist after restart, reset defaults. Compare
  graphics, FPS, shelf texture size, lighting, distance, shadows, look
  and movement. Rebuild via Manage Plex for rack density/order/departments.
- MSAA is disabled in the Android beta. Installing over an older build must
  ignore previously saved MSAA settings without resetting other preferences.
- Networking: default up to 50 artwork downloads, 45 store preparation workers,
  8 background workers, adaptive reductions/retry backoff; test with another
  Plex stream active, cold and warm cache.
- Storage: standard quality retains pre-existing artwork; compact/high only
  affect new downloads. Explicit selective clear regenerates data. Optional
  cache limit trims oldest artwork on exit from store, potentially requiring
  downloads next time. Leave unlimited for the full-library offline cache.
- Manage Plex: library selection per account/server, server switch, sign out
  and reconnect; check no other account's data appears.

Capture device, build number, network, title codec/resolution, expected/actual
result, screenshot and Plex Dashboard when reporting issues. Never include
Plex access tokens or credentials. See the [Phase 3 checklist](PHASE3_TESTING.md)
for the signed baseline and interactive store regression checks.
