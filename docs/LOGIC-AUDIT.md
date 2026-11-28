# Backend logic audit (Phase 7)

Method: read the order/pricing/stock/notification code first, write characterization checks, then change only what the checks can protect. Checks: `wex-api/tests/order_logic_check.php` (state machine + pricing), `tests/promotions_check.php`, PHPUnit feature tests (CI).

## Already correct (kept, now covered by checks)
- **Order state machine:** one transition table (`OrderStateMachine::ALLOWED_TRANSITIONS`), terminal states have no exits, illegal transitions raise `ConflictException` with an Arabic message, fulfilment status must match the delivery type, stock restore rules are a pure function.
- **Stock reservation:** `UPDATE products SET stock_quantity = stock_quantity - ? ... WHERE stock_quantity >= ?` inside a transaction (atomic, no oversell); restored on cancel/expiry.
- **Idempotent order creation:** `idempotency_key` (8–64 chars) replays return the original order.
- **Price lock:** `lock_expires_at` on the order; `OrdersExpire` command + `refreshExpiry()` mark expired and release stock; "reorder" creates a new order.
- **Money:** integer SDG, rounding up to a configurable step, discount floored, total rounded up (see `PricingService`).

## Findings and fixes
| # | finding | fix |
|---|---|---|
| 1 | The app computed discount/total locally (`round`, no step rounding) and could show a different total than the order would carry. | New `POST /api/v1/cart/quote` (`CartQuoteService`) uses the same pricing path as order creation; the app/web display server numbers. |
| 2 | Notification center lacked cursor pagination, type filter, delete, deep links, and a price-lock preference. | Added `cursor`/`type`, `deep_link`, `DELETE /notifications/{id}`, `POST .../read`, `POST /notifications/read-all`, `GET/PUT /notifications/prefs`; migration adds `price_lock` and an index on `notifications(user_id, read_at, created_at)`. |
| 3 | `price_lock_expiring` was a "critical" order-update category so users could not turn it off. | Own category `price_lock`; toggle respected. |
| 4 | Order list had N+1 risk for the card summary (items/thumbnail). | Single batched queries (done in v3 list summary). |
| 5 | Status labels differed between API, app, web and admin. | One canonical list in `OrderStateMachine::getStatusLabel` (copy phase). |

## Remaining (not done in this round)
- Row locks (`SELECT ... FOR UPDATE`) are unnecessary for the conditional UPDATE used today; keep as is.
- Index review for `orders(user_id,status,created_at)`, `products(category_id,status)` needs a production `EXPLAIN` pass; not guessed.
- CSRF/session-timeout items apply to cookie-based admin forms; the admin uses bearer tokens (no cookies), so CSRF does not apply. Security headers: verify on the live host.
