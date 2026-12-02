# Releasing the Wex app (Android, Google Play)

Nothing here was run on a device or in CI when it was written (Phase 5, no builds on the phone): the first CI run of the `release` job is the real test. Read its log before trusting any step below.

## What CI does (`.github/workflows/ci.yml`)
| Job | When | What |
|---|---|---|
| `verify` | every push, PR, tag, manual | `tools/verify_ui.sh`, `tools/lint_copy.py`, `tools/check_contrast.py`, source manifest permissions, `flutter analyze`, `flutter test --exclude-tags golden` |
| `release` | after `verify`; pushes to `main`, `stabilize`, `feat/release-v1`, `v*` tags, and manual runs. NOT on pull requests (forks included): they get `verify` only, no build, no artifact | release APK (sideload) + AAB (Play), obfuscated, always signed with the upload key, then the gates below, then artifacts |

Gates inside `release` (any failure fails the run):
1. `verify_ui.sh` and `check_contrast.py` again.
2. Dart obfuscation outputs exist: at least one `app.android-*.symbols` in `build/symbols/{apk,aab}` and a non-empty R8 `mapping.txt`.
3. `tools/check_manifest.py --apk`: permissions of the built APK (aapt2) must be inside the allowed list: INTERNET, POST_NOTIFICATIONS, ACCESS_NETWORK_STATE, WAKE_LOCK, VIBRATE, `com.google.android.c2dm.permission.RECEIVE`, `<package>.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`. The advertising id always fails. (The last five are added by firebase_messaging, flutter_local_notifications and androidx and are needed for push; `PLAY-CONSOLE-ANSWERS.md` in wex-web lists only the first two and must say the rest are push plumbing.)
4. 16 KB pages: `zipalign -c -P 16 -v 4` on the APK (64-bit libs must read exactly `(OK)`), then `tools/check_16kb.py` on the APK and the AAB (ELF `PT_LOAD` alignment of every arm64-v8a / x86_64 library, plus stored and aligned in the APK). A failing line names the library, so the owning plugin is known: upgrade that plugin (or the NDK it was built with).
5. `tools/verify_signing.sh`: before the build the keystore from the secrets must open and its certificate must be the upload key; after the build the APK (`apksigner verify --print-certs`, v2/v3, exactly one signer) and the AAB (`jarsigner -verify`, `keytool -printcert -jarfile`) must carry that same SHA-256, and the APK must not be debuggable (`aapt2 dump badging` and manifest). Expected upload certificate SHA-256 (constant `UPLOAD_CERT_SHA256` in the workflow): `97:E2:34:69:7D:D9:41:CA:86:ED:A8:96:FD:03:D8:A4:2B:C1:B2:88:84:ED:E4:71:BC:66:0F:F1:00:B8:69:34`. If the upload key is ever replaced, change that constant in the same commit.

Artifacts: `wex-app-release`: `app-release.aab`, `app-release.apk`; `wex-app-symbols-<run number>` (90 days): Dart symbols for AAB and APK + R8 `mapping-*.txt`. Keep the symbols of every build that reaches users.

## Secrets and variables (GitHub, repo settings; exact names)
Secrets:
- `ANDROID_KEYSTORE_BASE64`: the upload keystore, base64 on one line (`base64 -w0 wex-upload.jks`)
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS`
- `ANDROID_KEY_PASSWORD`

Variables (Settings, Secrets and variables, Variables):
- `API_BASE_URL`: production API base, for example `https://wex-technology.com/api/v1`. Empty means the app default (`WEX_ORIGIN` + `/api/v1`, origin `https://wex-technology.com`).
- `STORE_URL`: the Play listing URL (`https://play.google.com/store/apps/details?id=com.wextechnology.wex_app`). Used by the update link and the rating prompt when `/app-config` has none.

Passwords must not contain a backslash (they are written to `android/key.properties`, a Java properties file). The workflow writes `android/app/upload-keystore.jks` and `android/key.properties` at run time and deletes them at the end. Both are git-ignored. Never commit a keystore, a password or `key.properties`. The signing step fails fast, naming every secret that is missing or empty. There is no unsigned or debug build, anywhere.

## One-time setup
1. Create the upload keystore on a trusted machine: `keytool -genkeypair -v -keystore wex-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`. Back it up offline (password manager and an encrypted copy). Losing it is recoverable only through Play support (upload key reset).
2. Add the four secrets and two variables above.
3. Play Console: create the app (`com.wextechnology.wex_app`), enroll in Play App Signing, upload the first AAB to the internal testing track.
4. Fingerprints (OWNER): add the upload key and the Play app signing key SHA-1 and SHA-256 to the Firebase Android app and to the Google Sign-In OAuth Android client. Send the Play app signing SHA-256 to the web team for `assetlinks.json` (`docs/APP-LINKS.md`).
5. Replace `android/app/google-services.json` only if the Firebase app changes.

## Versioning
- `versionName` = `version:` in `pubspec.yaml` before the `+` (also passed as `APP_VERSION`, a test keeps it equal to `Env.appVersion`).
- `versionCode` = CI run number (`--build-number=${{ github.run_number }}`), which always grows. The `+N` in `pubspec.yaml` is ignored by the release job. If the run number ever falls behind a code already on Play (workflow renamed or repo moved), Play rejects the upload: bump by creating a manual dispatch run until the number passes it, or move to `run_number + offset` in the workflow.

## Cut a release (testing track first)
1. Make sure `verify` is green on the branch to release, and the wex-api production migrations are deployed (`php spark migrate --all`).
2. Bump `version:` in `pubspec.yaml` (for example `1.3.0+1`), update `Env.appVersion` default and release notes, commit.
3. Tag and push: `git tag v1.3.0 && git push origin v1.3.0` (or run the workflow manually on the branch).
4. Wait for `verify` and `release` to be green. Download `wex-app-release`.
5. Play Console, Testing, Internal testing, Create release, upload `app-release.aab`, paste the release notes, save and roll out. Add the tester emails or list; install from the opt-in link.
6. Run the smoke path in wex-web `docs/RELEASE-CHECKLIST.md` section D on a real device (Android 13+ and one 16 KB-page device or the Android 15 16 KB emulator image if available).
7. Closed or open testing (if the developer account requires it, see Play "Testing requirements"), then Production with a staged rollout (for example 10 %, 50 %, 100 %).
8. Only after the new build is live: set `latest_version` (and `min_supported_version` when a forced update is intended) in the admin settings.
9. Archive `wex-app-symbols-<run>` with the release (download, keep with the release record). Upload `mapping.txt` to the Play Console (App bundle explorer, Downloads) if the console asks for deobfuscation.

Decode a crash: `flutter symbolize -i stack.txt -d build/symbols/aab` (Dart frames), `retrace mapping-aab.txt stack.txt` (Java/Kotlin frames).

## Rollback plan
- Play cannot move users to an older version code. Halt the staged rollout in the console first.
- Publish a fixed build (higher code automatically: any new run). For a dangerous bug while the fix builds: turn on maintenance mode (`maintenance_enabled`, `maintenance_message_ar` in admin settings) or raise `min_supported_version` only after the fixed build is live.
- A known-good earlier AAB can be re-released only by rebuilding from its tag with a new run number (`workflow_dispatch` on the tag). Keep tags for every release.
- API and web rollback steps: wex-web `docs/RELEASE-CHECKLIST.md` section F.

## Debug and unsigned output is prevented here
- Only `flutter build appbundle --release` and `flutter build apk --release` exist in the workflow.
- `android/app/build.gradle.kts`: the release signing config is the only one used and has no fallback. A release task (`assemble|bundle|package|sign` + `Release`) without a complete `android/key.properties` (file present, `storeFile`, `storePassword`, `keyAlias`, `keyPassword` non-empty, keystore file exists) throws a `GradleException`. Any `assemble|bundle|package|install` + `Debug|Profile` task throws too, so a debug or profile artifact cannot be built by Gradle at all (this also means no `flutter run` on a device from this checkout). `isDebuggable = false` on release.
- The workflow refuses to start building when any signing secret is empty, then checks the keystore certificate, then (after the build) the certificate of both artifacts and that the APK is not debuggable. Artifacts are uploaded only when every check passed.

## Android configuration summary (Phase 5.1)
Versions are the ones in Flutter 3.47.9's own app template; none was changed.
- `compileSdk = 36`, `targetSdk = 36` (pinned in `android/app/build.gradle.kts`; Flutter's defaults are also 36). `minSdk` = max(Flutter's 24, 23).
- AGP 9.1.0, Kotlin 2.4.0, Gradle 9.3.1, JDK 17 source level (CI uses JDK 21 to run Gradle), NDK 28.2.13676358 (Flutter's `ndkVersion`; NDK r28 aligns native libraries to 16 KB by default). `google-services` plugin 4.4.2 (unchanged; the last green CI APK build used it with AGP 9.1.0).
- Packaging: `jniLibs.useLegacyPackaging = false` (uncompressed, page-aligned libraries; no `extractNativeLibs`).
- Release: R8 minify + resource shrink; `android/app/proguard-rules.pro` (Gson rules and models for flutter_local_notifications, flutter_secure_storage warnings, Play Core stubs); Dart `--obfuscate --split-debug-info`.
- Manifest: `allowBackup=false`, `dataExtractionRules` and `fullBackupContent` exclude everything, `usesCleartextTraffic=false`, `networkSecurityConfig` HTTPS-only with system CAs; there is no cleartext exception at all (no debug build exists). `enableOnBackInvokedCallback=true` (predictive back). Advertising id removed with `tools:node="remove"`. Activity `exported` is explicit; the only exported component of ours is `MainActivity` (launcher and App Links).
- No logs in release: `AppLog` is a no-op under `kReleaseMode`; no debug banner.
- Not done: native debug symbols (`ndk.debugSymbolLevel`) for the Play "no native debug symbols" notice (plugin libraries only); add `debugSymbolLevel = "SYMBOL_TABLE"` under `buildTypes.release.ndk` once a CI run shows the DSL accepts it under `android.newDsl=false`.

## In-app updates (Play In-App Updates API)
Package `in_app_update` 4.2.5 (exact pin; wraps `com.google.android.play:app-update` 2.1.0). Code: `lib/features/app_update/` (policy in `domain/update_policy.dart`, Play wrapper in `data/play_update_service.dart`, the interface tests fake).

Behaviour
- `min_supported_version` above the installed version: full-screen gate. Button 'حدّث الآن' runs the Play IMMEDIATE flow when Play allows it, otherwise opens the store page. No dismiss.
- A newer `latest_version` (or Play reports an update): bottom sheet on the home screen, once per release, at most one prompt per app start, never over checkout or an order page. 'لاحقًا' snoozes for 3 days. Play staleness >= 14 days or priority >= 4 shows the stronger wording and may repeat for the same release (still dismissible, still snoozable).
- Accepting starts a FLEXIBLE download: slim progress in the banner slot, then 'اكتمل التنزيل' with 'أعد التشغيل للتثبيت'. An ignored finished download is offered again on the next app start and on resume.
- Account screen: tap the version line ('التحقق من التحديثات').
- Store link order: `/app-config` `store_url`, then the `STORE_URL` build variable, then `https://play.google.com/store/apps/details?id=com.wextechnology.wex_app` (update flow only; the rating prompt still needs a configured `store_url`).

Only for builds installed from Google Play. A sideloaded APK, an APK from CI artifacts, or any other installer reports 'unsupported' (the plugin throws) and the app falls back to the store link. The plugin reports install status but not bytes, so the banner shows an indeterminate bar until a percentage exists.

How to test on a device
1. Upload build A (versionCode N) to the Play Console internal testing track (or internal app sharing) and install it from the Play opt-in link on a tester account. It must be a Play install.
2. Upload build B with a HIGHER versionCode (any later CI run) to the same track and wait until Play shows it as available to the tester (can take minutes; open the Play Store app and pull to refresh the app page once).
3. Open build A. For the sheet set `latest_version` above A's `versionName` in the admin settings API (or rely on Play detecting B); for the gate raise `min_supported_version`. Staleness and priority come from Play only (priority is set per release through the Play Developer API `inAppUpdatePriority`).
4. Check: sheet, 'لاحقًا' (no prompt for 3 days; clear app data to reset), download banner, restart prompt, resume after backgrounding, Account version tap, and the gate (immediate flow).
5. Internal app sharing links also work for in-app update testing when the same app is installed through a sharing link.

Manifest: the plugin and Play `app-update` add no permission and no component to the merged manifest (the plugin manifest is empty). `tools/check_manifest.py` allow-list is unchanged. Confirm in CI (`check_manifest.py --apk`, `check_16kb.py`): both are Java/Kotlin only, no native library.

## Golden tests
CI runs `flutter test --exclude-tags golden` (pixel comparisons depend on the host). After an intentional visual change: `flutter test --update-goldens --tags golden`, commit `test/goldens/*.png`, review the diff in the PR.

## Local checks (phone)
`flutter analyze`, `dart format`, `python3 tools/check_manifest.py --manifest android/app/src/main/AndroidManifest.xml`. Never build on the phone (gradle OOM); CI only.

## Config
- App id: `com.wextechnology.wex_app`; display name: «ويكس تكنولوجي».
- API origin: `--dart-define=WEX_ORIGIN=https://wex-technology.com` (default baked in), `API_BASE_URL`, `ENV`, `APP_VERSION`, `STORE_URL` (see `lib/app/env.dart`).
- Launcher icon: `assets/icon/app_icon.png`, navy adaptive background. Native splash: `wex_splash_bg` (#0A1A33 light, #070F1E dark), same colour as the Flutter splash's first frame.
- Push: `docs/PUSH_SETUP.md`. App Links: `docs/APP-LINKS.md`.

## Policy pages

Policies are served from the API pages (`GET /pages/{slug}`, `GET /pages/overrides`), the same pages as the web; the static `/policies/<slug>.json` exports are gone. Before a release, check in the admin that the eight pages (privacy, terms, returns, delivery, contact, faq, delete-account, about) are published; an unpublished page disappears from the Account list and shows "الصفحة غير متاحة حاليًا" if opened.
