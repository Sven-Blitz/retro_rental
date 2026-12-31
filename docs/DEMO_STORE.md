# Demo Store preview

A server-independent mode for Retro Rentals. Connect Plex remains the normal entry point; Explore Demo Store opens an entirely bundled catalog. No Plex login or invitation, remote endpoints, account token, public server, streaming host, or NAS storage is required.

## Included
- 105 titles: 102 historical movie metadata entries and three original playable motion-graphics samples.
- Historical entries are browse-only and contain only the film's title, year, original synopsis and an original geometric poster; no third-party film footage, soundtrack, film still, commercial poster, or restoration is distributed. They are not representations of a specific film edition. Historic titles are selected from pre-1931 cinema as a US public-domain candidate pool, but a separate rights review is required before adding any particular film edition, including restoration and soundtrack rights and distribution territories.
- Demo Features groups the three original samples, each 60 seconds, H.264/AAC (silent audio track), with a separate original English SRT. Audio tracks, pause, resume, seeking, subtitle selection and compact playback controls use the existing Media3 dialog. Native demo entry accepts only three fixed IDs and bundled Android raw resources, without Plex credentials or a remote URL. Local playback progress uses a dedicated SHA-256 scope. Plex network timeline reports/online subtitles/transcode are unavailable in demo mode.
- Existing storefronts, shelf geometry, title search, guide paths, rental queue and Continue Watching. Browse-only entries are explicitly marked and have no Watch/Resume buttons; they may still be queued.
- Entering demo cancels the current in-memory connection, never calls Plex sign-out/forget, never writes Plex inventory snapshots or prunes Plex caches. Returning to the title menu reconnects Plex using its saved session on demand. Queue and resume history are isolated by demo scope.

## Artwork and source context
All cover graphics and summaries were created for this project. Reproduce the art and catalog with tools/generate_demo_catalog.py (Pillow + DejaVu fonts; static geometric graphic motifs) and original animated samples with tools/generate_demo_motion.py (Pillow + FFmpeg); subtitles are original text. The cover atlas contains no historical film imagery. Reference for the public-domain candidate selection: https://ask.loc.gov/film-tv-video/faq/302791 and https://www.loc.gov/programs/national-film-preservation-board/film-registry/descriptions-and-essays/. A US public-domain date is not proof of global rights or specific edition rights.

## Reviewer access
App access should truthfully disclose that personal Plex-library access requires an existing Plex account with a server/library owner's permission. The in-app demo is openly accessible without Plex, providing an offline evaluation of the store, navigation, rentals and local media playback. It is not a substitute for a real Plex server if Google requires review of that connection, remote playback, remote subtitles, or account-specific functionality. Do not claim public access to the developer's private server. If requested, discuss acceptable review alternatives with Google before submission. No public demo Plex library or hosting is configured.

## Verification
CI runs headless demo startup/geometry/artwork/queue isolation/browse-only and sample detail tests, normal regression tests, signed Android APK export and Android raw resource verification. On a phone and TV verify a clean launch in airplane mode, all three samples, resume at an intermediate position, subtitles, back, menu navigation, library search/guide path, and switching to saved Plex without reauthentication. No production publish from this branch.
