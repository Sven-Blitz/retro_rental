# Signed Android release builds

Signed releases are built and published from `main`. Pull requests build without publishing.
The Android package ID stays `com.svenblitz.retrorental` and Android TV, ARM64,
32-bit ARM, x86_64 and the native Media3/vault plugin remain enabled.

## Choose the signing strategy BEFORE uninstalling anything

The current signed debug beta uses a persistent private certificate stored in
`RETRO_RENTAL_KEYSTORE_BASE64`. Android requires the same signing certificate
and package ID for an in-place update. Debug versus release is separate from
certificate identity. The existing key can sign a non-debuggable release.

## Recommended: reuse the existing Actions secret (no computer required)

The release workflow now uses `RETRO_RENTAL_KEYSTORE_BASE64` automatically if
no dedicated release signing secrets have been configured. It reads the key
only in the signing step, decodes it into a private temporary runner directory,
uses Godot's release export, verifies the APK certificate and non-debug flag,
and removes the temporary directory. No key or raw signing log is uploaded.

Keep that secret unchanged. You do not need three new secrets or a new keystore.
This preserves the existing signing identity for normal updates. The original
keystore uses the standard debug password, so the confidentiality of the
encrypted GitHub secret and the repository's write access is particularly
important. A GitHub secret is not a recoverable offline backup; if the secret
is deleted and no original key exists, future in-place updates may be impossible.
Do not try to retrieve the key from logs or build artifacts.

## Optional: dedicated release keystore

If you later locate a private local backup of the original PKCS12 key, you can
repackage the same private key/certificate with a strong new password and alias.
Changing an alias/password does not change the certificate. Only reuse a key
that has remained private; if it was exposed, use a new key and accept the
one-time migration below.

### On Windows (JDK 17 keytool; one-time)

Use a local folder outside the Git working tree. Install JDK 17 if necessary.
Open PowerShell in that folder. Substitute the path to your existing permanent
beta key, not a newly generated debug key.

```powershell
keytool -importkeystore -srckeystore "C:\PrivateKeys\retro-beta.keystore" -srcstoretype PKCS12 -srcalias androiddebugkey -destkeystore "C:\PrivateKeys\retro-release.p12" -deststoretype PKCS12 -destalias retro-rental
```

When prompted, enter a strong unique destination password (save it in your
password manager); the current source store password is the standard Android
debug password. Never supply the new password on the command line. PKCS12 uses
the same password for the store and key. Compare both SHA-256 fingerprints:

```powershell
keytool -list -v -keystore "C:\PrivateKeys\retro-beta.keystore" -alias androiddebugkey
keytool -list -v -keystore "C:\PrivateKeys\retro-release.p12" -alias retro-rental
```

They must be identical. GitHub secrets cannot be downloaded as plaintext; if
your existing private key backup is unavailable, do not attempt to retrieve
it from CI logs or print it in a workflow. Use the existing Actions secret by
default instead; create a new key only if you accept the data reset.

### Alternative: new permanent key (one-time data reset)

```powershell
keytool -genkeypair -keystore "C:\PrivateKeys\retro-release.p12" -storetype PKCS12 -alias retro-rental -keyalg RSA -keysize 4096 -validity 10000
```

Choose a unique strong password at the prompt, keep the key and its password
backed up in encrypted, separate private storage. Do not replace/regenerate
this key for subsequent builds. Losing it can prevent future sideload updates.

## Optional dedicated GitHub Actions secrets

No new secrets are needed for the recommended existing-key path. If you have
chosen to use a separate release keystore, open https://github.com/Sven-Blitz/retro_rental/settings/secrets/actions
and create all three of these repository secrets (partial setup fails closed):

| Secret | Value |
|---|---|
| RETRO_RENTAL_RELEASE_KEYSTORE_BASE64 | Base64 of the private release PKCS12 file |
| RETRO_RENTAL_RELEASE_KEY_ALIAS | retro-rental (or chosen alias) |
| RETRO_RENTAL_RELEASE_KEYSTORE_PASSWORD | your unique store/key password |

Copy the Base64 directly to your clipboard without printing it or writing
another plaintext copy of the key:

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("C:\PrivateKeys\retro-release.p12")) | Set-Clipboard
```

Paste ONLY into the GitHub secret value field, save it, then clear the clipboard
(`Set-Clipboard -Value ""`; also clear Windows clipboard history if enabled).
Base64 is not encryption. Never paste secrets into chat, logs, issues or Git.
Keep the existing `RETRO_RENTAL_KEYSTORE_BASE64` secret unchanged for debug
builds and the certificate comparison. Review changes to workflows before
running signed builds; only trusted contributors should have write access.
Never commit the keystore, password, Base64 or signed export credentials.

## Direct public APK downloads

Each successful, verified non-debug release build on `main` is
automatically published to [GitHub Releases](https://github.com/Sven-Blitz/retro_rental/releases).
Bookmark the permanent download URL:

https://github.com/Sven-Blitz/retro_rental/releases/latest/download/retro-rental.apk

No ZIP extraction is needed when using the release link. Every version has a
separate tag (`v0.4.N`), APK and SHA256SUMS.txt; existing releases are kept
unchanged. Debug APKs, failed verification, PR builds and builds that explicitly
allow a signing-key change are not automatically published. The publishing job
has repository contents write permission, but no signing secrets. Normal
builds retain their existing read-only permissions.

The public APK is suitable for sideload testing; CI verification is not a
substitute for device testing or a Play Store review. Actions artifacts
remain available temporarily for diagnostics.

## Build from your phone

1. Open https://github.com/Sven-Blitz/retro_rental/actions/workflows/android.yml
   in a browser signed in to the repository. The workflow may still display
   the workflow name may vary in older runs; choose Run workflow and select `main`.
2. Choose `release` if a build_type selector appears. A manual run on that
   branch defaults to release, as do normal pushes to the active branch.
3. Keep allow_signing_key_change off for an in-place update. Only enable it
   if intentionally migrating to a different key. If the UI does not show it,
   dispatch from GitHub CLI on a trusted PC:
   `gh workflow run android.yml --ref main -f build_type=release -f allow_signing_key_change=true`.
   For builds after an intentional key change, leave the override on for
   release runs until the legacy-certificate baseline is deliberately updated.
4. Wait for verification and the Publish verified release APK job. Download
   `retro-rental.apk` directly from the latest release link above (or choose
   a specific version in Releases). Use Bugjaeger to install it on the Shield
   over your trusted home network. Choose Update, not uninstall. If publication
   is intentionally skipped, the verified Actions artifact remains available.
5. A debug build can be selected in the manual workflow when offered, or
   requested with `gh workflow run android.yml --ref main -f build_type=debug`.
   It uses the original beta key. Debug APKs with a different key from the
   installed release cannot be installed over it. PRs run import/startup and
   native playback helper tests without accessing signing credentials.

CI preserves the existing run-number sequence for Android versionCode and
uses 0.4.N for versionName and Godot project version. A newly started workflow
run increments N; reruns keep the same number. Do not install an older run.
For local release builds choose the Android preset, configure the three
GODOT_ANDROID_KEYSTORE_RELEASE_* environment variables privately as documented
by Godot, prepare the same patched Gradle template as CI, set a version code
at least as high as the installed APK, and use --export-release.

## Upgrade and data checks

- Before installing, verify the APK's public signer fingerprint in
  signing-info.txt matches the known-good beta APK. Compare the package and
  version in apk-info.txt. CI also verifies video category, TV launcher,
  debug flag, architectures, native vault plugin and SHA256 checksum.
- Install over your existing debug beta on one test device first. If the
  package and certificate match, app files and Android Keystore identity
  should stay intact. Confirm Plex sign-in, device settings, rental queue,
  resume progress, cached box art, playback and TV remote navigation.
- If install returns UPDATE_INCOMPATIBLE or VERSION_DOWNGRADE, stop. Check
  certificate/package and version. Do not uninstall merely to retry.
- A genuinely different signing key requires a one-time uninstall and
  reinstall. First verify the new APK on a spare device; note preferences,
  queued titles and local progress without recording Plex access tokens.
  Plex server-side watch progress should be available after signing in again,
  but local-only settings, queue, artwork and checkpoints may be lost. The
  Android Keystore-backed encrypted session cannot be safely copied into a
  different signing identity. There is no automatic backup/restore in this
  change. Sign in again, rebuild the artwork cache and restore preferences
  manually. Never uninstall the production app for routine updates.
- Verify release runs on Shield and phone before public distribution. The
  release is a sideload APK, not a Play Store submission. Video category
  metadata does not guarantee the NVIDIA launcher will recategorize immediately.

Reference: https://docs.godotengine.org/en/4.6/tutorials/export/exporting_for_android.html

## Google Play Android App Bundle (AAB)

Signed release runs produce both the existing sideload APK and `retro-rental.aab`.
The public download link for the latest verified bundle is:

https://github.com/Sven-Blitz/retro_rental/releases/latest/download/retro-rental.aab

The AAB shares the package, version number and existing release certificate with
the APK, but separately targets Android 16 (API 36) for Google Play's phone-app
requirements. The APK's target SDK and normal sideload path are unchanged.
CI validates the AAB with pinned bundletool, verifies its JAR signing certificate,
manifest, native ABIs and 16 KiB load-segment/package alignment, and publishes
`AAB-SHA256SUMS.txt`. Debug builds remain APK-only. The bundle is not installable
directly; use the APK for testing today. New versions remain versioned on GitHub.

A Google Play developer account, Play App Signing enrollment, store listing,
data safety/privacy review, device tests and any required closed testing are
separate from creating this artifact. Recheck Play policy when ready to submit.
Google Play may use another signing certificate for distributed APKs; the
bundle's upload signature is not a guarantee that a Play-installed version can
upgrade the locally sideloaded APK. Review Play App Signing options before
enrolling. Do not delete the existing GitHub signing secret or disclose keys.

Play target API policy: https://support.google.com/googleplay/android-developer/answer/11926878

## Release DEX optimization (R8)

The generated Godot Gradle template is patched by `android-plugin/release_r8.py`.
R8 is enabled for the release variant only, for both the sideload APK and the
API 36 AAB. Debug/dev builds are unchanged. Keep rules protect the Godot JNI
bridge and the manifest-discovered RetroRentalVault plugin, including its
reflective methods; Media3 and its dependencies supply their own consumer rules.
Resource shrinking remains off because Demo Store media is loaded by name.

CI verifies that R8 produced a nonempty mapping with renamed classes and
that the exported DEX still defines the Godot and vault entry points. For the
AAB it verifies the embedded mapping too. The APK/AAB diagnostic reports are
included in the build artifact; retrace mappings are separately archived for
90 days when the repository is private. Do not treat class rename counts
as Google's 25% coverage measure. Check the uploaded bundle in Play Console.

Before merging the preview or distributing an optimized release, install the
signed APK as an update (never uninstall), verify the existing Plex session,
Demo Store playback and captions, Plex direct/transcoded playback, subtitles,
resume and navigation on phone, Shield and Fire TV. Test a Play-delivered AAB
build separately. If a runtime issue appears, inspect logcat and retrace with
the exact build's mapping; add targeted keep rules rather than disabling R8.
