# HOTFIX: blank tabs and "network limited" banner (1.3.0 build 11)

## Root causes
1. Blank tabs (PROVEN by a widget test that reproduces it in the real shell; 28 of 28 tab tests fail without the fix):
   `WexScaffoldShell` body was `Stack([Positioned.fill(tabs), FirstLaunchPushPrompt()])`. The prompt is a zero-size
   non-positioned child, and a loose Stack sizes itself to its non-positioned children, so the Stack collapsed to 0x0
   and every tab (all `Positioned.fill`) got zero constraints. The banner and bottom nav live outside the body, so they
   still showed: exactly the reported picture (banner + nav + blank dark body, all four tabs, whatever the network).
   Fix: `StackFit.expand`, tabs non-positioned.
2. Banner "network limited" (PROVEN as code defects, real trigger needs a device):
   - probe budget was 3 s: connect+TLS on slow mobile data can exceed it, so the probe failed;
   - a probe failing late overwrote the `online` state that real requests had just set (stale evidence won);
   - only 2xx counted as reachable (a 404/401/429/5xx on /health was "limited");
   - a response Dio could not decode was reported as a transport failure.
   Fix: any HTTP answer = reachable; /health then /app-config (on 404/405); 8 s total budget; a real response seen
   during a probe beats that probe's failure; undecodable responses are API errors.
3. Release config: CI passed `--dart-define=API_BASE_URL=` (empty, no repo variable). The app already fell back for an
   empty value, now also for malformed ones, and CI omits the define when empty. Production base = https://wex-technology.com/api/v1.
4. Google sign-in showed the Google message for any failure after the token was obtained (including API errors and
   unusable API answers). Now `GoogleOutcome.apiFailed` shows the API message, with the request id behind "التفاصيل".

## Dark theme
Palette contrast: `tools/check_contrast.py` 60 pairs, 0 failing. Tests pump all four tabs in dark and assert every text
reaches 4.5:1 on bg or surface (icons 3:1). No missing dark tokens found; the dark theme was not the cause.

## Endpoints the app calls vs wex-api Routes.php vs live server (GET, status only)
All app endpoints exist in Routes.php. No missing or mismatched endpoint found.
Public GET 200: /app-config /shop /categories /brands /spec-schema /promotions /products /products/facets /products/compare
/search/suggestions /shipping-zones /hero-slides /home-sections /pages/{slug}?lang= (policy, FAQ, contact pages; sends If-None-Match, 304 = keep the saved copy) /pages/overrides (which pages are published); /health 204.
Auth-only GET 401 without token (expected): /notifications /notifications/unread-count /me /orders /wishlist /alerts /push/preferences.
Not probed (non-GET, never called by this hotfix): /auth/*, /orders (POST), /orders/{n}/cancel|reorder|payment-proof, /cart/quote,
/coupons/validate, /wishlist (POST/DELETE), /alerts (POST/DELETE), /promotions/{id}/events, /push/subscriptions, /account/*,
/me (PATCH), /me/preferences (PATCH), /notifications/* (PATCH/POST/DELETE). All have matching route+verb in Routes.php.
Policy, FAQ, delivery, contact and about pages are served from the API pages above (stored in the database, edited in the admin) and read in the app at /policy/:slug. The app holds no policy text.

## Diagnostics
`--dart-define=SHOW_AUTH_DEBUG=true` (default false) shows a muted line under the banner: `path  status` or
`path  exceptionType` of the last failing call (query, tokens, emails stripped).

## Still needs a real device
- Confirm the blank tabs are gone on the Play build (code proof only; no emulator was run).
- Why the probe failed on that phone (DNS, TLS, slow connect, carrier block): use the debug line in a closed-testing build.
- Google sign-in end to end (plugin and backend client id).
