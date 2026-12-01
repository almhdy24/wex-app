# Returns sweep

Owner decision (final): no returns after receipt. The customer inspects the device at pickup or delivery. A clear technical defect that the device page does not state gets a full, immediate refund by transfer to the paying account. In every other case there is no return and no refund. No return window in days exists anywhere in the app.

## Wording (single source: web `docs/copy/strings.ar.json`, generated into `lib/l10n/strings.g.dart` by web `tools/gen_strings.py --app`)
| key | text | where it shows |
|---|---|---|
| `product.returnNote` | عاين الجهاز عند الاستلام. إذا ظهر فيه عيب تقني واضح يُرد إليك المبلغ فورًا، ولا إرجاع بعد الاستلام. | product screen directly under the sale note; checkout (review step, under the order summary) |
| `product.howto.4` | عاين جهازك عند الاستلام من المحل أو عبر التوصيل. | product screen, how to order, step 4 |
| `policy.returnWindow` | لا يوجد إرجاع بعد الاستلام. يعاين العميل الجهاز عند الاستلام، فإذا ظهر فيه عيب تقني واضح يمنع الاستخدام العادي ولم يُذكر في صفحة الجهاز، يُرد إليه المبلغ المدفوع فورًا. وفي غير هذه الحالة لا يُقبل الإرجاع ولا الاسترداد بعد الاستلام. | order details, policy card |
| `policy.refundMethod` | يُرد المبلغ المدفوع كاملًا، بالتحويل إلى الحساب الذي حوّل منه العميل. | order details, policy card |
| `Ar.returns` (account list label) | سياسة المعاينة والاسترداد (was: سياسة الاستلام والإرجاع) | account, support and policies |

Pipeline note: the generated Dart was produced by running the web generator against a scratch copy of the web JSON (web files untouched). `product.returnNote` and `product.howto.4` are already in the web JSON with the same text. `policy.returnWindow` and `policy.refundMethod` are NOT yet in the web `strings.ar.json`: they must be added there (right after `product.returnNote`) or `gen_strings.py --check --app` will report the app table stale. The only change to `strings.g.dart` is the generator output (`git diff lib/l10n/strings.g.dart`: 1 changed line, 3 added keys).

## Surfaces reviewed
Product page, cart, checkout, order details, FAQ screen (text comes from the API `/faq`), settings/account, onboarding, notification center (texts come from the server), error and empty states. The app itself contained no return window, no exchange, no refund promise. Only one label changed (`Ar.returns`). Kept deliberately: the support line "الدعم بعد البيع: N يومًا" (shown only when the product has `warranty_days`; it is support, not a return window) and "once per 90 days" (review prompt).

## STILL NEEDS OWNER
- Shop address, WhatsApp number, phone, bank accounts: served by the API (`/shop`, order payment accounts); not hardcoded in the app, unchanged.
- Delivery times and failed-delivery terms: not stated anywhere in the app; web policy values `delivery_time`, `failed_delivery` are still open.
- Server-side texts the app only displays: FAQ answers (`/faq`), CMS pages (`/pages/:slug`), push and in-app notification texts, `/app-config` `policy_urls.returns` page. They must carry the same policy (API agent: `SettingService` default). Not verifiable from the app repo.
- Store link (`store_url`) for the rating prompt.

## Lint and proof
`tools/lint_copy.py` gained three FAIL rules, applied to every Arabic string literal in code (and to English prose with refund/return/exchange, and to generated tables):
- `returns-period`: a return/refund/exchange word within 60 characters of a period (خلال 7 أيام, 14 يومًا, within 30 days).
- `returns-after-receipt`: a non-negated return/refund word in a clause that says after receipt/delivery/purchase.
- `returns-promise`: يمكنك/نقبل/ضمان/مجاني next to a return or exchange word.
Negation (لا, ولا, دون, بدون, غير) before the word exempts the clause, so the approved wording passes. `tools/prove_lint_returns.sh` plants 7 contradictions in a temp dir (all must fail with their rule id), checks that the 3 approved texts pass and that `lib` is clean.

Planted in `lib/zz_plant.dart` (removed afterwards):
```
FAIL [returns-period] return/refund period in days/hours is not part of the policy (no returns after receipt) -> lib/zz_plant.dart:1: يمكنك إرجاع الجهاز خلال 7 أيام من الاستلام.
lint_copy: 1 fail, 0 warn
exit=1
```
After removing the plant:
```
lint_copy: 0 fail, 0 warn
exit=0
```
Proof script (`bash tools/prove_lint_returns.sh`):
```
PROVEN  returns-period  <- يمكنك إرجاع الجهاز خلال 7 أيام من الاستلام.
        FAIL [returns-period] return/refund period in days/hours is not part of the policy (no returns after receipt) -> /data/data/com.termux/files/usr/tmp/tmp.85HvP4pU3
PROVEN  returns-period  <- استرداد المبلغ خلال 14 يومًا.
        FAIL [returns-period] return/refund period in days/hours is not part of the policy (no returns after receipt) -> /data/data/com.termux/files/usr/tmp/tmp.85HvP4pU3
PROVEN  returns-period  <- Return within 30 days.
        FAIL [returns-period] return/refund period in days/hours is not part of the policy (no returns after receipt) -> /data/data/com.termux/files/usr/tmp/tmp.85HvP4pU3
PROVEN  returns-after-receipt  <- نقبل الاستبدال بعد الاستلام.
        FAIL [returns-after-receipt] promises a return/refund after receipt (policy: none after receipt) -> /data/data/com.termux/files/usr/tmp/tmp.85HvP4pU3y/p/zz_plant.
PROVEN  returns-after-receipt  <- يُرد المبلغ بعد الاستلام عند الطلب.
        FAIL [returns-after-receipt] promises a return/refund after receipt (policy: none after receipt) -> /data/data/com.termux/files/usr/tmp/tmp.85HvP4pU3y/p/zz_plant.
PROVEN  returns-promise  <- يمكنك الاستبدال متى شئت.
        FAIL [returns-promise] promises returns/exchange (policy: inspect at receipt; refund only for a clear defect) -> /data/data/com.termux/files/usr/tmp/tmp.85HvP4pU3
PROVEN  returns-promise  <- ضمان الاسترجاع على كل الأجهزة.
        FAIL [returns-promise] promises returns/exchange (policy: inspect at receipt; refund only for a clear defect) -> /data/data/com.termux/files/usr/tmp/tmp.85HvP4pU3
PASSES  approved text: عاين الجهاز عند الاستلام. إذا ظهر فيه عيب تقني واض
PASSES  approved text: لا يوجد إرجاع بعد الاستلام. يعاين العميل الجهاز عن
PASSES  approved text: يُرد المبلغ المدفوع كاملًا، بالتحويل إلى الحساب ال
CLEAN  lib passes
exit=0
```

## BEFORE (HEAD, command below)
```
rg -n -i 'إرجاع|استرجاع|استرداد|ارجاع|استبدال|تبديل|مرتجع|يُرد|refund|return(s)? (within|policy)|[0-9]+[ -]?days?|ضمان' lib test docs assets tools README.md (excluding historical docs/copy-review*, docs/copy-changes*, doc comments)
```
docs/PROMOTIONS.md:28:- لا تضع أسعارًا أو وعودًا لا يمكنك الوفاء بها (ضمان، مدة توصيل) داخل النص.
docs/PROGRESS.md:52:- Review prompt after a delivered order (once per 90 days; no `in_app_review` package, store link only), Android App Links filters + `docs/APP-LINKS.md`.
docs/COPY-GUIDE.md:12:- **لا حقائق جديدة:** لا ضمان ولا مدد توصيل ولا أرقام هاتف ولا سياسات غير موجودة في الإعدادات.
docs/RELEASE.md:18:Artifacts: `wex-app-release`: `app-release.aab`, `app-release.apk`; `wex-app-symbols-<run number>` (90 days): Dart symbols for AAB and APK + R8 `mapping-*.txt`. Keep the symbols of every build that rea
test/features/review_test.dart:27:    test('once per 90 days', () {
test/features/product_test.dart:250:      expect(text.contains('ضمان'), isFalse);
lib/l10n/strings.g.dart:32:      'تُباع الأجهزة بالحالة الموضحة في هذه الصفحة. لا يوجد ضمان إلا إذا ذُكر في بيانات الجهاز.',
lib/core/strings.dart:108:  static const returns = 'سياسة الاستلام والإرجاع';
```

## AFTER (same command; extra hits are the new policy strings, the generated table, their tests and the lint tool)
```
lib/core/strings.dart:108:  static const returns = 'سياسة المعاينة والاسترداد';
lib/core/strings.dart:446:  static String get refundMethod => tr('policy.refundMethod');
docs/COPY-GUIDE.md:12:- **لا حقائق جديدة:** لا ضمان ولا مدد توصيل ولا أرقام هاتف ولا سياسات غير موجودة في الإعدادات.
lib/l10n/strings.g.dart:32:      'تُباع الأجهزة بالحالة الموضحة في هذه الصفحة. لا يوجد ضمان إلا إذا ذُكر في بيانات الجهاز.',
lib/l10n/strings.g.dart:34:      'عاين الجهاز عند الاستلام. إذا ظهر فيه عيب تقني واضح يُرد إليك المبلغ فورًا، ولا إرجاع بعد الاستلام.',
lib/l10n/strings.g.dart:36:      'لا يوجد إرجاع بعد الاستلام. يعاين العميل الجهاز عند الاستلام، فإذا ظهر فيه عيب تقني واضح يمنع الاستخدام العادي ولم يُذكر في صفحة الجهاز، يُرد إليه المبلغ المدفوع فورًا. وفي غير هذه الحال
lib/l10n/strings.g.dart:37:  'policy.refundMethod':
lib/l10n/strings.g.dart:38:      'يُرد المبلغ المدفوع كاملًا، بالتحويل إلى الحساب الذي حوّل منه العميل.',
docs/PROGRESS.md:52:- Review prompt after a delivered order (once per 90 days; no `in_app_review` package, store link only), Android App Links filters + `docs/APP-LINKS.md`.
lib/features/orders/presentation/order_detail_screen.dart:241:          Text(Ar.refundMethod, style: context.wex.bodyS),
docs/PROMOTIONS.md:28:- لا تضع أسعارًا أو وعودًا لا يمكنك الوفاء بها (ضمان، مدة توصيل) داخل النص.
docs/RELEASE.md:18:Artifacts: `wex-app-release`: `app-release.aab`, `app-release.apk`; `wex-app-symbols-<run number>` (90 days): Dart symbols for AAB and APK + R8 `mapping-*.txt`. Keep the symbols of every build that rea
test/product_screen_test.dart:211:        'عاين الجهاز عند الاستلام. إذا ظهر فيه عيب تقني واضح يُرد إليك المبلغ فورًا، ولا إرجاع بعد الاستلام.');
test/features/returns_policy_test.dart:16:      RegExp('إرجاع|ارجاع|استرجاع|استرداد|استبدال|تبديل|مرتجع|يُرد');
test/features/returns_policy_test.dart:20:  test('every shared string that mentions returns or refunds states the policy',
test/features/returns_policy_test.dart:26:    final returnsOnly = RegExp('إرجاع|ارجاع|استرجاع|استبدال|تبديل|مرتجع');
test/features/returns_policy_test.dart:30:      if (!returnsOnly.hasMatch(e.value)) continue; // refund method wording
test/features/returns_policy_test.dart:34:          RegExp('(^|\\s)لا\\s+(يُقبل\\s+)?(الإرجاع|إرجاع)|ولا إرجاع|لا يوجد إرجاع')
test/features/returns_policy_test.dart:42:      'inspection at receipt is part of the how-to and the refund method is by transfer',
test/features/returns_policy_test.dart:47:    expect(Ar.refundMethod, contains('بالتحويل إلى الحساب'));
test/features/returns_policy_test.dart:51:    expect(Ar.returns, isNot(contains('الإرجاع')));
test/features/returns_policy_test.dart:54:  testWidgets('order details show the returns policy and the refund method',
test/features/returns_policy_test.dart:82:    expect(find.text(Ar.refundMethod, skipOffstage: false), findsOneWidget);
test/features/product_test.dart:250:      expect(text.contains('ضمان'), isFalse);
test/features/review_test.dart:27:    test('once per 90 days', () {
```
