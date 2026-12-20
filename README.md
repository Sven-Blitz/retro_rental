# Retro Rental

Retro Rental turns your Plex libraries into a walkable video rental store inspired by the late ’80s and early ’90s. Browse shelves by genre or collection, pick up a case, and play something from your own library or a Plex server shared with you.

It’s an independently built Android and Android TV app inspired by Halcyon’s walkable video store. Retro Rental connects directly to Plex using your account. It doesn’t use Halcyon code or art, and it doesn’t require a Halcyon server, a browser, or a separate Retro Rental server.

**[Download the latest APK](https://github.com/Sven-Blitz/retro_rental/releases/latest/download/retro-rental.apk)** · [Latest release notes](https://github.com/Sven-Blitz/retro_rental/releases/latest) · [All releases](https://github.com/Sven-Blitz/retro_rental/releases)

## What you can do today

- **Walk the store or browse a 2D directory.** Explore a checkerboard lobby, teal and burgundy signs, and shelves of DVD cases. Genres and collections with fewer than 15 titles use square wire racks with 18 slots across four sides and three rows. Unused slots stay empty. Use a TV remote, touch controls, or a gamepad.
- **Find a title and follow directions to its shelf.** Search from Find a Movie or the Checkout desk. Directions are available from those search results, not from individual title pages.
- **Watch and pick up where you left off.** Open movie and TV-series details, browse seasons and episodes, use Continue Watching or your rental queue, and resume playback. The Android player supports compatible audio and subtitle tracks, including subtitle search through Plex when available. Title pages can play trailers when Plex provides them.
- **Browse multiple Plex servers together.** Select one or more servers your Plex account can access to fill a single store. Plex is the only supported media source.
- **Browse the last synced store offline.** After one successful online sync on this version, you can browse cached covers, title details, seasons and episodes, and edit your rental queue when Plex is unreachable. A small **Offline** badge shows when you’re browsing saved data. Playback and trailers still need Plex; movies aren’t downloaded.
- **Make the store yours.** Open Settings from the computer near Checkout. Customize the **Retro Rentals** banner, choose your menu colors, sharpen box fronts, or switch between **Genres and Collections** and **Just Genres** without restarting. The entrance overview explains the controls and points you to Checkout and Find a Movie. Look for Ashley’s Treats, the lobby’s popcorn and candy stand.

## Install and update

Download the APK directly; there’s no ZIP to extract.

| Device | What you need |
| --- | --- |
| **Android phones and tablets** | Android **7.0 (Nougat, API 24)** or newer. |
| **NVIDIA SHIELD TV / SHIELD TV Pro and other Android TV devices** | Android TV based on Android **7.0** or newer. |
| **Amazon Fire TV Stick** | A compatible model running Android-based **Fire OS 6 or newer**. Fire OS 5 and **Vega OS** models cannot install this APK. [Check your Fire TV model](https://developer.amazon.com/docs/fire-tv/fire-os-overview). |
| **Roku Stick / Roku TV** | This Android APK does not install on Roku. |

The APK includes ARM64, 32-bit ARM, and x86-64 support. The OS version is the installation minimum, not a guarantee of smooth 3D browsing or support for every video format. You’ll need a Plex account with access to a Plex Media Server.

For updates, install the new APK **over** the existing Retro Rental installation. Don’t uninstall or clear data first if you want to keep your Plex sign-in, artwork cache, and settings. On TV, use your remote to select the **Settings** computer in the front-right corner of the store, or open **Settings** from the title menu.

## Roadmap

**Phases 1–3: foundation shipped.** Plex sign-in and playback, the 3D store and 2D directory, remote navigation, shared-server browsing, title search and shelf guidance, and appearance controls are in the app. The app is available for direct download.

**Phase 4: store refresh and TV performance.** The new store, Plex multi-server browsing, and in-store Settings are here. Library loading adapts to Plex response times, and repeat visits open from the saved catalog after signing in. The store rotates recent releases, new library additions, and Staff Picks on the featured displays and posters. Roku development is paused.

1. Measure Plex reconnect, catalog loading, artwork and shelf preparation, and time to first usable input on the Shield. The goal is a cached start under 10 seconds, not a measured result.
2. Validate saved-catalog startup and background sync on real devices. Cover art loads as needed; a refreshed shelf layout appears the next time you enter the store.
3. On supported Fire TV Sticks, box fronts for every shelf and rack load in the background when you enter the store. You don’t need to walk up to a shelf to start loading its covers. Temporary connection errors are retried in the background. Cover resolution is unchanged. Next, measure memory use with large libraries.
4. Evaluate a lightweight **2.5D store** for lower-powered hardware. This would be a separate option from the existing 2D directory.
5. Test cached and cold starts, large libraries, shared-server switches, and longer playback sessions on Shield, Fire TV, and Android phones before calling Phase 4 complete.

## Feedback

[Report a problem or suggest a feature](https://github.com/Sven-Blitz/retro_rental/issues). For a problem, include your device model, the Retro Rental version, and what you were doing when it happened.
