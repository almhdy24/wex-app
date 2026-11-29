# UI audit v3 (baseline = v1.1.0 / feat/premium-ui-v2)

## Old-brand footprint before the Navy conversion (hits / files)
| area | hits | files |
|---|---|---|
| wex-app/lib + tokens | 20 | 1 (generated colors/tokens only) |
| wex-web/src | 31 | 2 (tokens) + ~24 files with legacy greys/old navy (#111833, #114ADB, #4B5B85) |
| wex-web index.html / manifests / favicon | old indigo + Tajawal + violet gradient splash | 5 |
| wex-api views (emails, install) | #0B3FBF #061A55 #EAF3FF #D5E2F7 | 12 |
| `teal` token names in app/web | 74 | ~25 |

## Confirmed defects (from the latest screenshots) and root cause
- **Home dead gap (~96px) between search and categories:** the promo area reserved space while empty: `SizedBox(height: 24)` after the carousel plus the search bottom padding and the strip padding were always laid out, and the carousel skeleton kept 172px while the request was pending. Fix: one `PromoZone` widget that returns `SizedBox.shrink()` including its own padding when there is nothing to show (Phase 3).
- **Trust row third cell wraps to 3 lines / unequal cells:** one long string in a three-column row. Fix: shorter copy ("استلام أو توصيل") + `IntrinsicHeight` equal cells.
- **Rail cards too tall with dead space under the stepper; portrait photo letterboxed and tiny; oversized condition pill:** rail height was `340 * textScale` fixed and the image used `contain` on a 4:3 tile. Fix: content-driven card height, `cover` crop from a server-made 4:3 card image, 11px tag (Phase 3).
- **Cart badge overlapping the bag icon:** badge positioned at the icon corner; moved inside a 44px box in v2, re-checked in Phase 3.
- **Order dates in wrong bidi order ("نوفمبر 26 2026"):** the day and year were joined with spaces inside an LTR isolate. Fix: one `DateText` that isolates each numeric run separately.
- **Timeline marks rejected steps with a green check:** fixed in v2 (node states); now covered by the order state machine in Phase 7.
- **Mixed dialect/MSA copy:** "ما لقيت اللي تبحث عنه؟", "نلقى", "لا طلبات نشطة الآن". Fix: Phase 2 copy loop + `tools/lint_copy.py`.

## Phase 1 result
All old-brand hex/rgb values and `teal` token names are gone from app/web/backend (`tools/verify_ui.sh . ../wex-web/src ../wex-api` exits 0). Remaining legacy tailwind-like greys/reds in web CSS (e.g. #64748B mapped; #EF4444, #F3F4F6) are not brand colors and are tracked as debt in docs/PROGRESS.md.
