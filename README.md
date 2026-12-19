# Retro Rental

Retro Rental turns your Plex library into a video rental store you can walk through. Browse shelves by genre or collection, pick up a case, and play something from your own library or a Plex server shared with you.

It’s an independently built Android and Android TV app inspired by Halcyon’s walkable video store. Retro Rental connects directly to Plex using your account. It doesn’t use Halcyon code or art, and it doesn’t require a Halcyon server, a browser, or a separate Retro Rental server.

**[Download the latest signed APK](https://github.com/Sven-Blitz/retro_rental/releases/latest/download/retro-rental.apk)** · [Latest release notes](https://github.com/Sven-Blitz/retro_rental/releases/latest) · [All releases](https://github.com/Sven-Blitz/retro_rental/releases)

## What you can do today

- **Walk the store or browse a 2D directory.** Explore movie racks, New Releases, and Staff Picks. Use a TV remote, touch controls, or a gamepad.
- **Find a title and follow directions to its shelf.** Search from Find a Movie or the Checkout desk. Directions are available from those search results, not from individual title pages.
- **Watch and pick up where you left off.** Open movie and TV-series details, browse seasons and episodes, use Continue Watching or your rental queue, and resume playback. The Android player supports compatible audio and subtitle tracks, including subtitle search through Plex when available. Title pages can play trailers when Plex provides them.
- **Switch servers and make the store yours.** Browse Plex libraries you can access, see the active server’s name on the store banner, choose primary and accent colors, or enable sharper box fronts. Ashley’s Treats is a decorative popcorn and candy stand in the lobby.

## Install and update

Download the APK directly; there’s no ZIP to extract. It includes ARM64, 32-bit ARM, and x86-64 builds for compatible Android phones and Android TV devices, including NVIDIA Shield and compatible Android-based Fire TV devices. Fire TV devices that don’t run Android apps cannot install this APK. You’ll need a Plex account with access to a Plex Media Server.

For updates, install the signed APK **over** the existing Retro Rental installation. Don’t uninstall or clear data first if you want to keep your Plex sign-in, artwork cache, and settings. On Shield, press **Back** while walking to return to the title menu, then select **Settings** with the remote.

## Roadmap

**Phases 1–3: foundation shipped.** Plex sign-in and playback, the 3D store and 2D directory, remote navigation, shared-server browsing, title search and shelf guidance, and appearance controls are in the app. Signed APKs are distributed through GitHub Releases.

**Phase 4: faster startup and better performance on TVs.** The items below are planned, not claims about the current build.

1. Measure Plex reconnect, catalog loading, artwork and shelf preparation, and time to first usable input on the Shield. The goal is a cached start under 10 seconds, not a measured result.
2. Open from the saved catalog and artwork after validating the Plex session. Sync library changes in the background without forcing a full artwork refresh or leaving nearby shelves blank.
3. Reduce peak artwork memory and tune automatic performance presets for Shield and lower-powered Fire TV devices. Keep manual controls and the sharper box-front option.
4. Evaluate a lightweight **2.5D store** for lower-powered hardware. This would be a separate option from the existing 2D directory.
5. Test cached and cold starts, large libraries, shared-server switches, and longer playback sessions on Shield, Fire TV, and Android phones before calling Phase 4 complete.

## Development and releases

Retro Rental uses Godot and Android Media3. The stable branch is `main`; Phase 4 development starts from `phase-4`. Pull requests run checks without publishing an APK. GitHub Actions publishes verified, signed release APKs from `main`.

- [Android release and signing guide](ANDROID_RELEASE.md)
- [Beta testing](BETA_TESTING.md) · [Phase 3 test checklist](PHASE3_TESTING.md) · [Validation record](VALIDATION.md)
- [Asset credits](ASSETS.md)

**Before every merge into `main`:** Compare this overview with the result of the pull request. Update the purpose, shipped features, install/compatibility information, and roadmap in the same PR wherever the change affects them. Move delivered work from the roadmap into the shipped summary, keep unverified targets labeled as such, and use the permanent release link rather than hard-coding a build number. If none of the public information changes, record that review in the PR checklist instead of rewriting unchanged text.
