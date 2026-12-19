# Retro Rental for Roku

This is a Roku-native development preview in the same repository as Android, not
a converted APK. The app source lives in `roku/app/`. The Android source and
signed release workflow remain separate. Nothing in this branch is a consumer
Roku release.

## What the preview does

- Opens into an original navy-and-gold video store with two racks and near/far
  case layers. Roku SceneGraph draws the depth effect; this is not Godot or a
  free-walking 3D engine.
- Uses the Roku remote: Left/Right selects a case, Up/Down changes racks, OK
  opens the case, and Back returns.
- Plays one public HLS sample, Big Buck Bunny, from Staff Picks in Roku's native
  Video node. The other cases are layout fixtures. No media-server account is used,
  no Plex, Jellyfin, or Emby server is contacted, and there is no playback telemetry in the preview.
  The public sample is served by Mux when a tester chooses to play it; media
  is not bundled. Title and artwork are fixtures only.

## Developer smoke test

Run `python3 roku/tools/package.py /tmp/retro-rental-roku-dev.zip` from the
repository root. The same ZIP is available as an Actions artifact on
`roku-dev`; extract the artifact wrapper to get the developer ZIP. Do not
extract the inner ZIP before uploading it to your own Roku through its
[Development Application Installer](https://developer.roku.com/dev/docs/developer-setup).
Roku developer mode is for testing your own device, not a way to distribute a
public app. The ZIP has no Android APK and does not belong in Downloader.

On Roku, check that the store fills the screen, every case can be reached by
remote, OK opens details, the sample plays and responds to pause/seek, Back
returns to details and then to the same case, and retrying after a network
failure works. Confirm on both a Streaming Stick and a Roku TV before making
any device support claim. Static compiler and archive checks cannot substitute
for those device tests.

## Media sources

The client is planned to support **Plex, Jellyfin, and Emby** as separate
provider connections, all using the same shop and player. The catalog boundary
already maps fixture responses to the same movie/series/season/episode records
and handles malformed and empty pages separately. Sign-in, live library
requests, artwork downloads, and playback sessions for all three providers are
**not connected in this preview**. Switching sources will require an explicit
account and server selection, and any caches will be scoped to that selection.

References: [Plex Media Server API](https://developer.plex.tv/pms/),
[Jellyfin API](https://api.jellyfin.org/), and
[Emby Items API](https://dev.emby.media/reference/RestAPI/ItemsService/getItems.html).

## Next milestones

1. Exercise the prototype on real Roku hardware. Compare the layered store with
   a flatter 2D directory for responsiveness and readability.
2. Implement Plex link and secure discovery first. Add Jellyfin and Emby sign-in and
   authenticated library paging with their own authorization methods. Keep routing
   and failures explicit; never bundle credentials or hard-code a user's server.
3. Replace fixture cases with provider artwork and metadata. Add a short sequence of
   connected aisle views so moving between sections feels like walking through
   the store. Reuse the visual language and navigation ideas from Android,
   not the Android/Godot binaries.
4. Test each provider through Roku's own player: compatible direct play,
   server-supported fallbacks, subtitles, and resume. No feature
   should be called shipped before it passes a real-device check.
5. Package on an enrolled Roku and use Roku's Developer Dashboard for invited
   beta testers, then pursue certification before a public Streaming Store
   listing. Do not commit signing credentials.

## One download page, two install paths

`download/index.html` is a draft chooser that works with a narrow phone
screen and TV remotes. Android links directly to the existing public APK. Roku
correctly says **In development** and has no misleading ZIP install button.

Once Roku has an approved listing, point the Roku button at that listing and
publish this chooser at a stable HTTPS URL. Point a shared Downloader code
at the chooser rather than a file. A Roku owner can open that same chooser on
their phone and add the Roku version through Roku's account or on-device
Streaming Store. For private Roku testing, use Roku's own beta access code
separately; it is not an Android Downloader code. See
[Roku app publishing](https://developer.roku.com/dev/docs/channel-publishing-guide).
This branch does not create a public download code or publish a Roku app.
