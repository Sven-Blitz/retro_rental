# Retro Rental — Phase 3 interactive store

This update builds on the signed Phase 1/2 beta (Build 109). Existing direct
playback, Plex connection, store controls, and download settings are unchanged.

## Search and walking directions

- Walk to the new **Find a Movie** kiosk near the entrance. Tap the kiosk or
  face its screen and press Select on a TV remote/controller.
- Search by title, genre (for example Action), collection/department name, or
  year. Filter movies, shows, episodes and recommendations. On TV, the Keyboard
  button provides a remote-navigable keyboard; phones can type in the field.
- A matching department gets a **Guide to [department] section** action.
  Individual movies and shows have **Guide** in their results and **Guide to
  shelf** on their details. An episode guides to its series shelf.
- Selecting a guide returns to the 3D store and draws a teal arrow trail along
  walkable aisles. The destination cover gets a matching outline. The route
  recalculates if you move away from it; Back or Clear route cancels it. No
  automatic movement is performed.
- If a genre has no dedicated rack (e.g., all titles are in collections), use
  individual results instead. The route is computed from the actual current
  floor plan, not an assumed aisle number.

## Checkout

- Inspect a movie or episode and choose Add to rental queue. Direct Watch/Resume
  remains available. Checkout shows the ordered queue and lets you play its
  next available title, move it first or remove it.
- The counter shows a live queue count. Face either side and Select, or tap.
- The queue is local to the Android installation and scoped to the connected
  Plex account/server. It stores only rating keys and preserves the order
  across restarts. It is not a purchase, billing action, Plex Watchlist, or
  automatic removal after playback.
- Check queue persistence, duplicate prevention, reorder/remove, and account
  isolation. Test the empty queue and excluded/unavailable libraries.

## Other interactive features

- The Continue Watching kiosk opens the existing server/local progress view.
- Exit the 3D room to use Browse library & rentals on the main menu. It offers
  a 2D directory, checkout, and Continue Watching after catalog preparation.
- Recommendations prioritize unwatched movies using cached watched-genre
  affinity and Plex ratings.
- Movie details include Watch trailer (if available), using locally available
  Plex extras in the existing native player.

## Beta checks

1. Navigate to more than one department and individual title, including far
   racks, back/side walls, and different shelf rows. Confirm arrows do not go
   through fixtures; walk off the route and confirm correction.
2. Return from search/checkout/Continue Watching using Android Back and
   controller B. Ensure the store resumes without moving the camera.
3. Test phone touch and TV remote/controller search and station selection.
4. Check direct Watch/Resume, episode navigation, subtitles and all previous
   settings. Verify warm-cache reentry does not re-download the entire library.
5. Confirm floor arrows and cover outline are visible on phone and Shield TV.

## Trailer TV and store music

- Turn left from the entrance to find **Trailer TV**. Select it with the Shield
  remote or tap it on a phone. Browse movies by most recently added, then select
  one to check your Plex server for a local trailer. Test a title with a trailer
  and one without. If a trailer is available, it opens in the existing native
  player, not on the 3D screen. Verify that it does not change movie progress.
- Back from the movie returns you to the same list page. Back again returns you
  to the same place in the store. The 2D Library & rentals menu also has Trailer TV.
- In **Settings → Store atmosphere → Store music**, cycle from Off (default) to
  Low or Medium and save. Confirm that music plays in the 3D store, pauses in
  Settings, on detail screens, during playback, and in the background, and
  resumes when you return to the store. Relaunch and confirm the setting persists.
- Separately try **Animated lobby TV** (Off by default). Confirm the CRT shows
  an original silent promo when enabled and static signage otherwise. Compare
  Shield/phone frame rate with the animation on and off, then leave and reenter
  the store. No promo video should run during playback or in the background.
