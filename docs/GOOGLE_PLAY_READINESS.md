# Google Play readiness — Retro Rentals
Updated 2026-12-31. This is an engineering inventory and a submission checklist, not a legal certification or a completed Play Console declaration.

## App identity and initial release
- Package: `com.svenblitz.retrorental`; app: Retro Rentals; developer: Blitz Media Productions.
- Category: Entertainment; free app (verify in console).
- Support: retrorentals.app.support@gmail.com; policy: https://retro-rental.pages.dev/privacy
- Main release artifacts: https://github.com/Sven-Blitz/retro_rental/releases/latest
- Release workflow exports API 36 AAB, validates bundletool, signer, ABI, TV manifest and 16 KiB native load alignment. It also publishes an independent API 35 sideload APK. This is not Play approval.

## Data inventory and draft Data Safety mapping
Reconfirm against the final Play artifact, merged manifest, dependency graph and actual device/network behavior. Google treats off-device transmissions to third parties as collection, even if Blitz does not receive them. Do not claim “no data collected” or “no sharing” without completing the form's exception analysis.
| Data | Handling | Candidate Play disclosure |
| --- | --- | --- |
| Plex account ID and authentication token | Received from Plex for linking, session validation and library access. Token and server ID encrypted with Android Keystore AES-GCM in no-backup private storage; sent in X-Plex-Token to authorized service. | Personal info / user IDs; authentication data; app functionality, account management |
| Random installation/client identifier | Generated locally in plex_service.gd, persisted in plex_client_id.txt and sent in X-Plex-Client-Identifier to Plex/server; not an advertising ID. | Device or other identifiers; app functionality |
| Library/media identifiers, server/library selection, artwork, metadata, subtitle requests | Plex and authorized media servers queried for catalog and playback. Metadata/artwork cached locally, names and IDs can describe a user's library; subtitle search may cause Plex/server-side third-party requests. | App activity / app interactions, other user-generated content or applicable data categories; app functionality |
| Playback activity, title/track ID, position, duration, play/pause state | PlexPlaybackProgress.java sends timeline requests to selected Plex server; also stores account/server-scoped local checkpoints. | App activity / interactions; app functionality |
| Device/platform version and app identity | Timeline and playback headers include platform, OS version, device name (fixed label), product/version; standard networking exposes IP and transport details to destination. | Device or other IDs where applicable; app functionality |
| Local settings and rental queue | Stored on device; queue does not change Plex watch history. No developer upload identified in reviewed paths. | Local-only processing generally excluded from collection; confirm final build |
| Beta support contact and feedback | Separate website composes user-sent email; contact email, platform, optional model and Plex access type received in support inbox. Feedback via GitHub public issues. | Website/support handling is covered by policy; assess whether any in-app flows transmit it |

No independent analytics, ads, account registration service or developer media server was found in reviewed app source/direct dependency declarations. This is not a claim about every transitive dependency, hosting provider, endpoint, or final manifest. Optional versus required must reflect real user choices; Plex authorization is needed for the main experience. Review data categories and user-initiated sharing exceptions in the live form, not by guesswork.

### Security and retention
- Plex PIN linking uses HTTPS endpoints, server discovery filters HTTPS connections, redirects disabled in Godot metadata requests. Native playback must require HTTPS and attach credentials only to the selected Plex origin; confirm redirects, HLS, subtitle and live playback on phone and TV.
- The encrypted session can be cleared via sign-out. Cached content for current scope is cleared; local queues, settings, bookmarks, other cached scopes and client ID may remain. Android Clear storage removes app-local data; Plex account authorization and server-side history are managed through Plex. Do not claim sign-out erases everything.
- No Retro Rentals account creation UI was identified; existing Plex accounts are linked. Evaluate the account deletion questions according to the shipped app; do not claim Plex account deletion within Retro Rentals.
- Beta contact removal requests must be handled by the support inbox owner, including removing tester email from lists when appropriate. Review policy commitments and actual retention practices.
- Source files: scripts/plex_service.gd, scripts/plex_cache.gd, scripts/rental_queue.gd, scripts/main.gd, android-plugin/RetroRentalVault.java, PlaybackRequest.java, RetroRentalPlayer.java, PlexPlaybackProgress.java, install_player_dependencies.py, export_presets.cfg.

## Permissions and third-party licenses
The export preset explicitly requests INTERNET and ACCESS_NETWORK_STATE. Inspect the final merged manifest (including any library-added permissions, features, exported components) and dependency tree; check Google Play SDK Index and native security advisories.
Device settings provides an offline Open-source licenses panel displaying the Godot engine license, engine component copyrights and license texts from the actual runtime, plus Media3 and OkHttp attribution and font provenance. Original store art/geometry/music provenance documented in ASSETS.md. Godot engine and bundled libraries have license and attribution obligations; see https://godotengine.org/license/ and https://docs.godotengine.org/en/stable/about/complying_with_licenses.html. Media3 1.6.1 and OkHttp are Apache 2.0 upstream; review exact transitive dependency versions and license/NOTICE files rather than assuming all are identical. Preserve corresponding copyrights and notices for the distributed artifact. Fonts and original ticket artwork provenance is recorded in ASSETS.md. Confirm Plex API terms/trademark usage separately. Do not use copyrighted commercial poster art in listing/reviewer demo without permission. No new music or media is added by this update.

## App access review
In Play Console declare that functionality requires Plex access. Prepare a dedicated non-admin Plex account with only a public-domain/original/authorized demo library shared to it. Verify outside the home network without a VPN. Never share personal Plex credentials or admin access. Keep the reviewer account and demo library available for review; put credentials only in Play Console's protected reviewer instructions, not GitHub, public docs, or chat.
Suggested reviewer instructions (fill only in Play Console):
1. Open Retro Rentals and choose Connect Plex / link account.
2. On a separate browser open https://plex.tv/link, sign in using the dedicated reviewer account and enter the displayed link code.
3. Choose the shared demo server and its authorized demo library, save and open store.
4. Walk through the shelves, select a title, play/resume, and use Find a Title / directory. The app needs an online reachable Plex server for streaming.
Provide reviewer access without expiring one-time login credentials or extra unhandled approval steps. Test the exact instructions on a clean installation.

## Release gate
- [ ] Verify public policy page and accessible in-app link/text on cold-launch phone and Android TV.
- [ ] Confirm privacy policy disclosures against final APK/AAB manifest, dependency inventory and observed network flows.
- [ ] Confirm shipped open-source credits/notices and rights to all listing visuals.
- [ ] Complete Play Console Data Safety, audience, ads and content rating questionnaire, app access.
- [ ] Validate non-debug signing certificate acceptance in Play Console; legacy CI key may use a debug-origin certificate even when the app is non-debuggable. Do not delete the original key or switch signing identity without a migration plan. Verify Play distribution certificate before telling APK users they can update in place.
- [ ] Test Play-delivered install and an update over a compatible sideload, API 36 mobile behavior, TV D-pad/back/playback, HLS, 16 KiB device behavior. No private credentials or screenshots in public bug reports.
- [ ] Prepare genuine phone and TV screenshots and approved graphics; use the original logo, authorized artwork and actual app captures.
- [ ] Run internal then closed test, if required, and enroll Android TV form factor. No Play production publication is authorized by this checklist.

Official Google references:
https://support.google.com/googleplay/android-developer/answer/10144311
https://support.google.com/googleplay/android-developer/answer/10787469
https://support.google.com/googleplay/android-developer/answer/9859455
https://support.google.com/googleplay/android-developer/answer/9842756
https://support.google.com/googleplay/android-developer/answer/9888072
