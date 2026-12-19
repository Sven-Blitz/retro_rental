# Android media sources preview

This development branch does not replace the public Android APK. Roku is not part of this work.

The first screen asks whether to use Plex, Jellyfin, or Emby. Connect to one
provider, then select servers from that provider only. To switch, go back to the
provider screen (or open Media sources from the Plex title menu).

- **Plex:** Sign in once and select one or more accessible servers. Their libraries populate the same 3D store, with titles, artwork and playback tied to their original servers. The selection is saved and can be changed in Manage Plex. The checklist appears after Plex sign-in or reconnection, with your previous choices preselected.
- **Jellyfin and Emby:** Add a server in Media sources using a trusted HTTPS address. The separate, remote-friendly 2D browser can list titles from several selected accounts from the chosen provider and play compatible movies and TV episodes directly. These accounts are kept for the current app session. They do not yet populate the 3D store alongside Plex. Transcoding fallback and provider watch-progress sync are not included.
- **Store banner:** Settings → Appearance lets you change the 3D store's banner independently of your servers. Clear the custom text to restore **Retro Rentals**.

## Verify before public release

1. Select two accessible Plex servers (including a shared one); browse artwork and play a title from each. Confirm the same selection after restarting and that an unreachable server reports a failure rather than replacing the working store.
2. Try a real Jellyfin and Emby server with trusted HTTPS; verify that an Emby server cannot be selected with a Jellyfin server, then test a movie and a TV episode with direct play.
3. On Shield and Fire TV, edit the banner with the D-pad, restart to check persistence, and clear it to restore the default. On phone, test touch entry and playback.
4. Check a signed in-place upgrade retains the previous Plex sign-in and settings.

Run the fixture suites with the matching Godot editor:
```sh
godot --headless --path . --script res://tests/alternate_server_smoke.gd
godot --headless --path . --script res://tests/source_picker_smoke.gd
godot --headless --path . --script res://tests/plex_multi_server.gd
godot --headless --path . -- --smoke-test
```

References: [Plex API](https://developer.plex.tv/pms/), [Jellyfin API](https://api.jellyfin.org/),
[Emby authentication](https://dev.emby.media/doc/restapi/User-Authentication.html).
