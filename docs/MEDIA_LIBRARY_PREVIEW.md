# Media library preview

Retro Rentals can build a store from selected movie, TV, music, and audiobook libraries across selected Plex servers. This is an isolated Android preview, not a replacement for the signed public stable release. Install the preview alongside the regular app.

1. Connect your Plex account and select one or more servers.
2. Select the movie and TV libraries to include. Each Plex music library cycles through **Off → Music → Audiobooks**. Plex does not have a separate audiobook library type, so this classification is yours to choose.
3. Select **Save & open store**. Books and albums appear once per album, with square cases. Use Find a Title to search across the selected catalog.
4. Choose **Settings → Media libraries** to change your selection and reload the store. Existing movie and TV selections are preserved when upgrading a compatible stable installation; new audio libraries default to Off.

Music albums open a track list, and audiobooks open a chapter list. A book resumes an in-progress track or the first unplayed track using Plex playback metadata and local bookmarks. Audio playback supports direct streaming, listening speed and current-player sleep timers. Enable **Store track progress** in the Plex audiobook library's Advanced settings for resume between compatible players. Audiobook chapter markers embedded inside a single file are not yet shown as individual chapters; separate numbered files are exposed as tracks. Background playback with the phone screen locked is not yet supported. The preview does not add offline audio downloads.

For accurate metadata, organize local audio in artist/author and album/book folders and use accurate embedded track, album, and artist tags. No music or audiobook server configuration is changed by Retro Rentals; it reads the libraries the Plex account is authorized to access.

Please test direct audio playback on a Shield or Android phone, a single-file audiobook and a multi-track audiobook, then check that the prior position resumes after closing the player. Only the preview app may need reinstalling between preview builds; the regular app should remain installed.
