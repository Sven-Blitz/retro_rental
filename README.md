# Retro Rentals

<img src="assets/retro_rentals_ticket.png" width="480" alt="Retro Rentals, your neighborhood video store.">

Your neighborhood video store. Walk the aisles of a 3D rental shop, browse your Plex movies, TV shows, music and audiobooks, and pick something to watch or listen to. Browse by genre or collection, pick up a DVD-style or square audio case, and play something from your own library or a Plex server shared with you. The store takes its cues from the late ’80s and early ’90s.

It’s an independently built Android and Android TV app inspired by Halcyon’s walkable video store. Retro Rental connects directly to Plex using your account. It doesn’t use Halcyon code or art, and it doesn’t require a Halcyon server, a browser, or a separate Retro Rental server.

**[Download the latest APK](https://github.com/Sven-Blitz/retro_rental/releases/latest/download/retro-rental.apk)** · [Latest release notes](https://github.com/Sven-Blitz/retro_rental/releases/latest) · [All releases](https://github.com/Sven-Blitz/retro_rental/releases)

## What you can do today

- **Walk the store or browse a 2D directory.** Explore a late-’80s and early-’90s neighborhood video store with warm wall lighting, woodgrain shelf ends, framed movie posters, and DVD-style cases. The movie posters on the walls and shelf ends rotate together without duplicates. The search and continue-playback podiums are at the tile edge and open from either side, with fitted sign headers. Shelf guidance uses softly outlined, hovering teal chevrons and a floating diamond destination rather than a painted floor line. Audio libraries add square album and audiobook cases. Movies are organized into nine genres (Action, Comedy, Romance, Thriller, Drama, Science Fiction, Adventure, Family, Horror) using Plex tags. The first matching main genre wins; otherwise related tags map into these departments, and unknown tags fall back to Drama. Genres and collections with 1–8 titles share standard shelves, one labeled row per group. Groups with 9–14 titles use square wire racks with 18 slots across four sides and three rows; groups with 15 or more have dedicated shelves. Unused slots stay empty. Use a TV remote, touch controls, or a gamepad.
- **Find a title and follow directions to its shelf.** Search from the Find a Title (Find a Movie for video-only stores) or Checkout desk. Directions are available from those search results, not from individual title pages.
- **Watch and pick up where you left off.** Open movie and TV-series details, browse seasons and episodes, use Continue Watching or your rental queue, and resume playback. The Android player supports compatible audio and subtitle tracks, including subtitle search through Plex when available. Movie and TV title pages display 3D VHS cases; audiobooks display 3D CD jewel cases. Synopses scroll separately above compact playback controls.
- **Choose media libraries from multiple Plex servers.** Select which movie and TV libraries to include, then classify individual Plex Music libraries as Music, Audiobooks or Off. Use Settings → Media libraries to change your selection without restarting. New music and audiobook libraries default to Off; existing movie and TV selections are retained.
- **Listen to music and audiobooks.** Browse album and book covers, track or chapter lists, then stream with playback speed and resume controls. Book progress uses Plex track metadata and local playback bookmarks. Enable Store track progress in the audiobook library’s advanced settings. Embedded M4B chapter navigation and background playback with the phone screen locked are not yet supported.
- **Browse the last synced store offline.** After one successful online sync on this version, you can browse cached covers, title details, seasons, episodes, albums and audio track lists, and edit your rental queue when Plex is unreachable. A small **Offline** badge shows when you’re browsing saved data. Playback still needs Plex; media downloads are not enabled.
- **Make the store yours.** Open Settings from the computer near Checkout. Customize the **Retro Rentals** banner, choose your menu colors, sharpen box fronts, or switch between **Genres** (the default) and **Genres & Collections** under Store layout without restarting. Saved layout choices are kept when updating. The entrance overview explains the controls and points you to Checkout and Find a Movie. Look for Ashley’s Treats, the lobby’s popcorn and candy stand.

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

**Phase 4: complete.** The neighborhood video store, Plex multi-server browsing, in-store Settings, and offline browsing of the last synced store are available on Android. Featured displays and posters rotate recent releases, new library additions, and Staff Picks. On supported Fire TV Sticks, the store queues shelf and rack covers in the background without waiting for you to walk up to them. The shelf texture defaults to 128 px on Fire TV and 192 px on other devices. Change it in **Settings → Graphics & performance**.

**Latest branding update.** The blue-and-gold ticket-stub mark now appears on the Android launcher and throughout the store. Two tickets flank the overhead banner’s name, which defaults to **Retro Rentals** and can be changed in Settings.

**Startup and Android TV maintenance.** Store preparation now reports progress as shelves, fixtures, and DVD cases are built. Android TV builds include dedicated ticket-stub launcher artwork. The media library selector is included in the Android package so the title screen loads correctly after updating.

**Media library expansion.** Select movies, TV, music and audiobooks by library across your Plex servers, with dedicated audio shelves and foreground listening controls. [Media library guide](docs/MEDIA_LIBRARY_PREVIEW.md). Background audio and embedded audiobook chapters remain future ideas.

**Maintenance and future ideas.** Startup, large-library performance, and playback checks continue as device maintenance. A separate lightweight 2.5D store and movie downloads are deferred. Plex remains the only supported media source. Roku and direct smart TV builds are not in active development.

## Feedback

[Report a problem or suggest a feature](https://github.com/Sven-Blitz/retro_rental/issues). For a problem, include your device model, the Retro Rental version, and what you were doing when it happened.


### Store Design 2.0 preview

Open **Settings → Appearance → Storefront design**, cycle through the designs, then select **Save & return**. The choice is device-local, and works independently of the existing primary/alternate color settings.

| Design | Exterior & interior |
| --- | --- |
| Neighborhood Video (default) | Original neighborhood storefront, maple laminate endcaps, open steel racks and patterned plum carpet. |
| Video Superstore | Broad canopy, cream laminate end panels, blue textured carpet and dark full-height wire grids and baskets. |
| Retro Neon | Electric pink and mint lighting strips, purple fascia and violet carpet. |
| Millennium Video | Silver/blue-green exterior styling, slate flooring and silver wire fixtures. |

All four designs use three-tier freestanding racks with lowered end panels and genre signs, while wall shelving retains four tiers. With ten cases per ordinary tier, freestanding faces can hold up to 30 titles and wall faces up to 40; large libraries automatically gain the faces they need. The clear aisle between rack rows is halved, the front row moves toward the carpet edge, and the rear aisle matches the spacing between rows. Side-to-side rack spacing, compact tower dimensions, duplicate stock, promotional rotation, movie posters, Plex artwork and media selection are preserved. All designs now have entirely open welded-wire rack faces with angled backrests, three-dimensional basket floors and retaining lips, slim metal supports and edge-banded end panels. Movie cases fit their sleeve artwork more naturally and lean into the baskets. Wall and promotional displays use real wire geometry as well. Artificial front lobby window panels are removed; the entrance doors remain. The overhead Ashley's Treats sign is removed in every design; the concession counter, striped awning, candy and popcorn remain. Viewing the store while changing a design rebuilds its fixtures with resident artwork reused and restores the previous position when clear; active wayfinding and shelf selection reset during the rebuild.

Every design uses shared fixture meshes and small spatial instance batches. Performance retains open wire grids and baskets with wider spacing; Balanced and Quality increase density. The rack geometry changes in place when selecting a graphics preset, without remapping shelf stock. The original Android renderer and AA safety behavior are retained.

This branch builds signed test artifacts through Android Actions without publishing to public Releases. It uses the same Android package and release signing certificate as main, so installing a preview may update the production app in place. It does not require uninstalling or deleting Plex data. Test on the target hardware before merging. OpenXR remains an independent branch.
