# Retro Rental — Phase 3 interactive store

Phase 3 feature work is complete in
[signed Android Build #120](https://github.com/Sven-Blitz/retro_rental/actions/runs/50238247712#artifacts).
This is the sideload beta baseline. The checks below remain useful for
device regressions and are not a claim that every combination passed.

## Search and walking directions

- Walk to the new **Find a Movie** kiosk near the entrance. Tap the kiosk or
  face its screen and press Select on a TV remote/controller. At the checkout
  counter, choose **Find a title** to use the same search.
- Search by title, genre (for example Action), collection/department name, or
  year. Filter movies, shows, episodes and recommendations. On TV, the Keyboard
  button provides a remote-navigable keyboard; phones can type in the field.
- A matching department gets a **Guide to [department] section** action.
  Individual movie and show results have **Guide** at either front desk after
  entering a search. An episode guides to its series shelf. Title details and
  the 2D directory never offer walking directions.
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
- Movie and TV series details show **Watch Trailer** when Plex supplies a
  recognized local or online trailer. The existing Android player opens it.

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
6. On Shield, exit and relaunch with an existing artwork cache. If the app
   closes during preparation, record the loading step and capture the Android
   crash log before clearing data. Review logs before sharing.

## Detail trailers and store music

- The front-of-store Trailer TV and its animated promo setting are removed.
  Search, Continue Watching, checkout, and the separate store soundtrack remain.
- Open a movie and a TV series with a known trailer in the official Plex app,
  including an online-only trailer and, if available, a local trailer. Verify
  Watch Trailer appears after Plex responds. Use touch and the Shield remote.
- Test a title with no trailer and switch between detail cards quickly. The
  button must not show the previous title's trailer. Finish or exit a trailer
  and verify the title's watch progress and the rental queue are unchanged.
- Repeat the online-only test under a free shared account. Retro Rental does
  not check the viewer's Plex Pass status, but does require Plex to expose the
  trailer and allow it to play for that account. When Plex doesn't return a
  supported trailer, no button is shown.
- In **Settings → Store atmosphere → Store music**, test Off, Low, and Medium,
  saving and relaunching. Music should pause in Settings, on detail screens,
  during playback, and in the background.

## Shared Plex server

- Use a Plex account that can open another person's movie or TV library in the
  official Plex app. In Retro Rental open **Manage Plex & storage → Change
  server**, pick the shared server, then open a title from one of its libraries.
- With direct remote access unavailable, repeat with Plex Relay enabled and
  verify library loading. Test playback separately.
- If a server is unreachable, confirm its error is shown without needing to
  sign in again. Press Back and verify your existing store still opens.

- Use **Refresh server list** before retrying if server routes changed since
  launch. If it still fails, capture the Local / Remote / Relay error lines.
  They should show error types, not addresses or tokens.
- If Plex advertises an unreachable local IP, a working remote route should
  still open. If none works, the app should return an error in around 12 seconds.
  Back cancels the attempt without replacing your previously connected server.

## Custom store colors

- In **Settings → Appearance**, use the remote's D-pad and Select (or tap)
  to pick a **Primary color** and an **Alternate color** independently.
- Compare the draft swatches, then choose **Save & return**. Check the title
  menu, 3D signs and trim, details, and shelf highlight. Poster art, genre
  markers and the guide route should keep their original colors.
- Relaunch to verify the saved pair persists. Cancel should leave the theme
  alone, and **Blue** and **Gold** restore the classic look without changing
  other settings.

## Server name banner
- The lobby banner over the catalog reads `<server name> Rentals`. Change
  servers from **Manage Plex & storage** and verify it uses the newly connected
  server's name. A failed switch should not rename the existing store.
- Confirm the reverse side still points toward Checkout and Featured.

## Slightly sharper shelf covers
- In **Settings → Graphics & performance → Shelf texture resolution (next load)**,
  choose **140 px (slightly sharper)**, save, and fully close and reopen the app
  before comparing the same shelf and viewing distance to **128 px**.
- 140 px is opt-in. It uses the same downloaded artwork without clearing the
  disk cache or requesting larger images. The typical shelf texture has about
  20% more pixels than at 128 px. Compare smoothness on Shield and Fire TV.
