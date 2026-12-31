# Demo Store preview

The Demo Store is an independent, offline evaluation of Retro Rentals. Connect Plex remains the normal means of browsing and watching a personal Plex library. No account, invitation, developer server or runtime Internet access is required for the demo.

## Catalog and artwork

72 titles: 71 archival film titles and one original captioned test reel. The 68 archival art sources (original posters, vintage trade ads, lobby cards and historical film stills) and five film editions are individually recorded in [the source manifest](../tools/demo_archive_sources.json), including source pages and SHA-256 pins. Three additional titles use actual frames from the verified archival films, formatted into a cover with the title and year. The original test reel retains its own original cover. The public-domain candidate entries without reviewed artwork are not shown; their stable rating keys are reserved in the source catalog. No generic historical artwork is shown. The collection can be extended once additional art is verified.

## WATCH NOW

A dedicated collection and fixed lobby display on the Staff Picks rack group all six playable entries; the five archival films face the front, with the captioned reel and a selection of films on the reverse side. Unlike Staff Picks, this display never rotates to a browse-only entry. The other demo titles are labeled browse-only and never expose Watch/Resume. No Plex storefront layout, Staff Picks behavior or real library is modified.

| Title | Edition duration | Source |
| --- | --- | --- |
| One Week (1920) | 24:26 | [Video-only Wikimedia edition](https://commons.wikimedia.org/wiki/File:One_Week_(1920).webm), Buster Keaton / Edward F. Cline |
| Frankenstein (1910) | 12:06 | [Library of Congress copy on Wikimedia](https://commons.wikimedia.org/wiki/File:Frankenstein_-_Edison_Mfg._Co.,_1910.webm), J. Searle Dawley / Edison |
| The Great Train Robbery (1903) | 11:51 | [Wikimedia edition with audio removed](https://commons.wikimedia.org/wiki/File:The_Great_Train_Robbery_(1903)_-_yt.webm), Edwin S. Porter |
| Humorous Phases of Funny Faces (1906) | 3:00 | [Library of Congress copy on Wikimedia](https://commons.wikimedia.org/wiki/File:Humorous_Phases_of_Funny_Faces_HD.webm), J. Stuart Blackton |
| The Enchanted Drawing (1900) | 1:29 | [Library of Congress copy with audio omitted](https://commons.wikimedia.org/wiki/File:The_Enchanted_Drawing.ogv), J. Stuart Blackton |
| A Night at Retro Rentals (original) | 1:00 | Local test reel, original English SRT and silent audio track |

These are full archival short films, not modern trailers or feature-length films. The five archival sources contain only a video stream. No soundtrack is copied, downloaded from another source, or added. All films are converted for local playback as 240p H.264 without cutting frames intentionally; their historical image quality and aspect ratios are retained. Frankenstein begins at source timestamp 4s; the playable duration is approximately 726s after timestamp normalization. Combined film payload measured locally: 48.2 MB. One original test reel is retained to exercise audio-track selection and descriptive subtitle configuration; archive films are intentionally silent and have no new subtitle track. Resume, pause, seeking and local progress are available for all playable titles.

Source copyright status is documented by Wikimedia Commons and source institutions; the pre-1931 editions are public domain in the United States. Confirm rights for planned distribution territories before production distribution, especially for artwork in jurisdictions with longer protection periods. Do not assume modern restorations, soundtracks or other editions are covered. See https://ask.loc.gov/film-tv-video/faq/302791.

## Build architecture

The verified artwork atlas is committed for offline Godot import. To regenerate it, run `python3 tools/prepare_demo_archive.py` (Python 3.11+, Pillow, FFmpeg, DejaVu fonts). CI runs `--films-only` to acquire the explicitly listed original video-only sources, verifies the pinned SHA-256, stream types and duration, and transcodes the full film with a conservative size cap. The output is cached by manifest and script hash. Android packages use fixed raw resource IDs; the native bridge accepts only six whitelisted keys. The APK and AAB verification matches all seven exact media/caption byte hashes against the bundled files. No runtime network fetching, user URL input, or Plex credentials are used for the demo. The original sample generators reproduce the old original test artwork and reel.

Local demo progress and rental queue use a dedicated scope. Entering demo cancels live Plex connection, not saved credentials; returning can reconnect on demand. The demo does not write Plex snapshots or prune Plex caches. 

## Reviewer access and verification

Truthfully disclose that personal Plex libraries require Plex account/server permission. The demo enables browsing, navigation, rentals, local playback and resume, with subtitle testing via the original reel. It does not replace real Plex access for review of Plex account connection, online subtitle search, remote playback, or account-specific functionality. If Google requires that, discuss acceptable alternatives with Google before submission.

CI checks demo startup and the WATCH NOW group and display, playable and browse-only details, queue isolation, normal regression tests and signed APK/AAB byte-content checks. On phone/TV verify in airplane mode: artwork, both sides of the WATCH NOW display, five films (including resume), original reel captions, playback controls, and switching back to Plex with saved credentials. No production publish from demo-store-preview.
