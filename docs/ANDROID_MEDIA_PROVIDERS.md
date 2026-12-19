# Android media-provider development

This branch prepares direct Android connections to Plex, Jellyfin, and Emby.
The current Android release still connects only to Plex. The existing account
link, secure route selection, artwork cache, playback controls, and progress
paths are unchanged.

The new adapter implements Jellyfin and Emby HTTPS authentication, library
listing and paged movie/series/season/episode catalog requests with a stable
device identifier supplied by the caller. Tests cover fake server responses,
provider-specific headers and endpoints, credential cleanup, safe address
parsing, and the normalized store shape. It is not wired into the user-facing
Android menus or playback and is not ready to distribute.

## Integration order

1. Keep existing Plex sign-in as-is. Add a media source choice for Plex,
   Jellyfin, and Emby, with remote-first address and credential entry. For
   Jellyfin and Emby validate sign-in and list libraries before switching the
   current source. Start with servers reachable over HTTPS with a trusted
   certificate. Don't turn off certificate validation to support a server.
2. Connect the adapter to a provider-aware catalog pipeline and artwork download
   path. Cache, queue, and resume namespaces must be isolated by provider,
   server, and user, even if two services return the same media identifier.
   Validate and bound sync; keep the last working source until a replacement
   succeeds. Cancel in-flight results on every switch.
3. Connect existing Media3 UI to provider-specific playback info, direct play,
   supported server fallbacks, and progress. Keep authentication same-origin;
   never put tokens in logs, media links, or catalog caches. Plex subtitle search
   and trailer endpoints stay Plex-specific unless an equivalent is validated.
4. Verify real sign-in and playback for all three before enabling in a signed
   public APK, including modern Jellyfin and Emby, remote-only SHIELD and
   Fire TV, phone touch, and an upgrade that retains the previous Plex account.

References: [Jellyfin API](https://api.jellyfin.org/),
[Emby user authentication](https://dev.emby.media/doc/restapi/User-Authentication.html),
[Emby library views](https://dev.emby.media/reference/RestAPI/UserViewsService/getUsersByUseridViews.html).

Run the fixture suite with the matching Godot editor:
```sh
godot --headless --path . --script res://tests/alternate_server_smoke.gd
```
