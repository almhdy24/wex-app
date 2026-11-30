# Android App Links (product and order pages open in the app)

## What the app does
- `AndroidManifest.xml` has an `autoVerify` intent filter for `https://wex-technology.com`
  with the path prefixes `/products/`, `/p/` and `/orders/`.
- GoRouter already has the routes: `/products/:slug`, `/p/:slug` (redirects to the product), `/orders/:number`.
  Flutter hands the link path to the router (`flutter_deeplinking_enabled` is set).
- Product links shared from the app use the store's own pattern: `https://wex-technology.com/products/<slug>`.
- If the site origin changes, change the `android:host` value in the manifest (it cannot read `--dart-define`).
  `www.` needs its own `<data android:host>` line and its own assetlinks file.

## What the web team must publish
Serve this file at `https://wex-technology.com/.well-known/assetlinks.json`:

```json
[
  {
    "relation": ["delegate_permission/common.handle_all_urls"],
    "target": {
      "namespace": "android_app",
      "package_name": "com.wextechnology.wex_app",
      "sha256_cert_fingerprints": ["<SIGNING_CERT_SHA256_PLACEHOLDER>"]
    }
  }
]
```

Requirements (Android refuses verification when any of them is missing):
1. HTTPS with a valid certificate, answer `200` with `Content-Type: application/json`.
2. No redirect on that URL (not even http to https or non-www to www) and no login or bot challenge.
3. It must not be answered by the SPA fallback (`index.html`). On the Vite static host this means
   the file lives in `public/.well-known/assetlinks.json` and `.htaccess` must not rewrite `/.well-known/`.
4. `sha256_cert_fingerprints` holds the SHA-256 of the certificate that signs the installed APK:
   - Play distribution: the **App signing key** from Play Console, App integrity (not the upload key).
   - APKs signed locally or by CI: the SHA-256 of that keystore (`keytool -list -v -keystore <file>`).
   Several fingerprints may be listed (Play signing key plus the CI key).
5. The package name is `com.wextechnology.wex_app`.

The fingerprint is NOT invented here: it is a placeholder until the owner gives the real value
(listed in `wex-web/docs/OWNER-INPUT.md`).

## Check
- `adb shell pm get-app-links com.wextechnology.wex_app` shows `verified` for the host.
- `adb shell am start -a android.intent.action.VIEW -d https://wex-technology.com/products/<slug>` opens the app.
- Google's checker: `https://digitalassetlinks.googleapis.com/v1/statements:list?source.web.site=https://wex-technology.com&relation=delegate_permission/common.handle_all_urls`

## Not verified on a device
CI builds the APK only; verification and link handling were not exercised on a phone.
