# Copy changes 1 (admin, wex-web)

Paths relative to wex-web/src. Line = line at time of edit.


## __tests__/admin-phase3.test.jsx

- 38: `toContain('بانتظار التحويل')` -> `toContain('في انتظار التحويل البنكي')`
- 39: `toContain('مراجعة الإشعار')` -> `toContain('قيد المراجعة')`

## __tests__/admin-primitives.test.jsx

- 90: `toContain('بانتظار التحويل')` -> `toContain('في انتظار التحويل البنكي')`
- 93: `toContain('تم تأكيد الدفع')` -> `toContain('تم التأكيد')`
- 96: `toContain('تم التسليم بنجاح')` -> `toContain('تم التسليم')`

## __tests__/payment-states.test.jsx

- 366: `toContain('مراجعة الإشعار')` -> `toContain('مراجعة إشعار التحويل')`
- 388: `toContain('طلب يتيم بدون إشعار دفع قيد المراجعة')` -> `toContain('طلب قيد المراجعة بلا إشعار تحويل')`
- 389: `toContain('إعادة الطلب إلى بانتظار التحويل')` -> `toContain('إعادة الطلب إلى حالة في انتظار التحويل البنكي')`

## app/adminRoutes.js

- 113: `title: 'العروض والإعلانات'` -> `title: 'العروض والبنرات'`  (ADM-111)
- 140: `title: 'الإعلانات'` -> `title: 'الإعلانات والتنبيهات'`  (ADM-111)

## components/admin/AdminPushSection.jsx

- 122: `'جاري الإرسال...'` -> `'جارٍ الإرسال...'`  (ADM-028)

## components/admin/ImageManager.jsx

- 126: ``تم رفع ${okCount} صور، وفشل رفع ${failed}`` -> ``تم رفع ${okCount} من الصور، وتعذر رفع ${failed}``  (ADM-130)

## content/admin.ar.js

- 34: `users: 'المستخدمين'` -> `users: 'المستخدمون'`  (ADM-108)
- 40: `'أقسام الرئيسية'` -> `'أقسام الصفحة الرئيسية'`  (ADM-114)
- 64: `'المتبقي: {count} أجهزة'` -> `'المتبقي: {count}'`  (ADM-030)
- 70: `'تنبيه أمني عاجل: لا توجد حسابات دفع بنكية مفعلة حالياً! لن يتمكن العملاء من سداد قيمة طلباتهم عبر بنكك.'` -> `'لا توجد حسابات دفع مفعّلة. لن يتمكن العملاء من إتمام التحويل عبر بنكك. فعّل حساباً أو أضف حساباً جديداً.'`  (ADM-022)
- 80: `قبل انتهاء الحجز'` -> `قبل انتهاء تثبيت السعر'`  (ADM-036)
- 82: `'متبقي على مهلة الحجز: {time}'` -> `'المتبقي على تثبيت السعر: {time}'`  (ADM-036)
- 108: `(اختياري)...'` -> `(اختياري)'`  (ADM-144)
- 208: `'تم تحديد {count} جهاز'` -> `'المحدد: {count}'`  (ADM-031)
- 266: `وقيمة التوصيل بـ ج.س'` -> `وقيمة التوصيل بالجنيه'`  (lint tatweel)
- 327: `'تحذير أمني: تعديل الحسابات البنكية يمس مسار التحويلات المالية للمتجر مباشرة. أي خطأ في رقم الحساب أو اسم المستفيد قد يتسبب في تحويل أموال العملاء إلى وجهة غير صحيحة. هل أنت متأكد تماماً من صحة البيانات؟'` -> `'أي خطأ في رقم الحساب أو اسم المستفيد يحوّل أموال العملاء إلى جهة خاطئة. راجع البيانات قبل الحفظ.'`  (ADM-024)
- 500: `'جاري التحميل...'` -> `'جارٍ التحميل...'`  (ADM-027)
- 37: `announcements: 'الإعلانات'` -> `announcements: 'الإعلانات والتنبيهات'`  (ADM-111 consistency)
- 266: `وقيمة التوصيل بالجنيه'` -> `وقيمة التوصيل (ج.س)'`  (lint tatweel)

## pages/admin/AdminAnnouncementsPage.jsx

- 9: `import { api } from '../../api/client';` -> `import { api } from '../../api/client';
import { formatDate } from '../../utils/formatters';`  (ADM-057 import)
- 211: `new Date(item.starts_at).toLocaleDateString('ar-SD')` -> `formatDate(item.starts_at)`  (ADM-057)
- 213: `new Date(item.ends_at).toLocaleDateString('ar-SD')` -> `formatDate(item.ends_at)`  (ADM-057)

## pages/admin/AdminAuditLogsPage.jsx

- 16: `/**
 * Human-readable Arabic sentence` -> `const STATUS_AR = {
  pending_payment: 'في انتظار التحويل البنكي',
  payment_review: 'قيد المراجعة',
  confirmed: 'تم التأكيد',
  processing: 'قيد التجهيز',
  ready_for_pickup: 'جاهز للاستلام',
  out_for_delivery: 'خرج للتوصيل',
  delivered: 'تم التسليم',
  completed: 'تم التسليم',
  cancelled: 'ملغي',
  expired: 'منتهي الصلاحية',
};
const ROLE_AR = { admin: 'مدير النظام', staff: 'طاقم العمل', customer: 'عميل' };

/**
 * Human-readable Arabic sentence`  (ADM-052/053 helper)
- 68: ``من "${details.old_status}" `` -> ``من «${STATUS_AR[details.old_status] || details.old_status}» ``  (ADM-052)
- 69: ``إلى "${details.new_status}"`` -> ``إلى «${STATUS_AR[details.new_status] || details.new_status}»``  (ADM-052)
- 86: `إلى دور "${details.role || details.new_role || ''}"`` -> `إلى صلاحية «${ROLE_AR[details.role || details.new_role] || details.role || details.new_role || ''}»``  (ADM-053)

## pages/admin/AdminBrandsPage.jsx

- 286: `يترك فارغاً للتوليد التلقائي` -> `اتركه فارغاً ليُنشأ تلقائياً`  (ADM-075)

## pages/admin/AdminCategoriesPage.jsx

- 272: `مثال: لابتوبات، موبايلات...` -> `مثال: حواسيب محمولة، هواتف`  (ADM-072)
- 307: `يترك فارغاً للتوليد التلقائي` -> `اتركه فارغاً ليُنشأ تلقائياً`  (ADM-074)

## pages/admin/AdminDashboardPage.jsx

- 311: `>بانتظار التجهيز<` -> `>قيد التجهيز<`  (ADM-013)
- 322: `>جاهز للاستلام بالمحل<` -> `>جاهز للاستلام<`  (ADM-014)
- 333: `>مع مندوب التوصيل<` -> `>خرج للتوصيل<`  (follow-up status)
- 350: `{formatCount(low_stock_products.length)} أجهزة قارب مخزونها على النفاد.` -> `مخزون {formatCount(low_stock_products.length)} من المنتجات على وشك النفاد.`  (ADM-032)
- 381: `تتطلب قرار فوري` -> `تتطلب قراراً فورياً`  (ADM-033)
- 392: `{formatCount(exchange_rate.rate_sdg || 650)} ج.س` -> `{exchange_rate.rate_sdg ? `${formatCount(exchange_rate.rate_sdg)} ج.س` : 'غير محدد'}`  (ADM-034)
- 426: `مهلة التحويل المتاحة للعميل` -> `مدة تثبيت السعر المتاحة للعميل`  (ADM-035)

## pages/admin/AdminOrderDetailPage.jsx

- 211: `تمت معالجة الطلب وإعادته لحالة بانتظار التحويل` -> `أُعيد الطلب إلى حالة في انتظار التحويل البنكي`  (ADM-017)
- 472: `المبلغ الإجمالي المدفوع: ` -> `الإجمالي: `  (ADM-046)
- 682: `طلب يتيم بدون إشعار دفع قيد المراجعة` -> `طلب قيد المراجعة بلا إشعار تحويل`  (ADM-018)
- 685: `هذا الطلب وصل لحالة مراجعة الدفع بدون وجود سجل إشعار دفع معلق. يمكنك إعادة الطلب لمرحلة بانتظار التحويل لفك التعليق.` -> `هذا الطلب قيد المراجعة ولا يوجد له إشعار تحويل. أعده إلى حالة في انتظار التحويل البنكي.`  (ADM-020)
- 688: `إعادة الطلب إلى بانتظار التحويل` -> `إعادة الطلب إلى حالة في انتظار التحويل البنكي`  (ADM-015)
- 399: `nextStepAction = 'مراجعة الإشعار'` -> `nextStepAction = 'مراجعة إشعار التحويل'`  (follow-up)

## pages/admin/AdminOrdersPage.jsx

- 19: `label: 'بانتظار التحويل'` -> `label: 'في انتظار التحويل البنكي'`  (ADM-012)
- 20: `label: 'مراجعة الإشعار'` -> `label: 'قيد المراجعة'`  (ADM-012)
- 23: `label: 'مع المندوب'` -> `label: 'خرج للتوصيل'`  (ADM-012)
- 24: `label: 'مكتمل ومستلم'` -> `label: 'تم التسليم'`  (ADM-012)
- 26: `label: 'منتهي' }` -> `label: 'منتهي الصلاحية' }`  (ADM-012)

## pages/admin/AdminPaymentAccountsPage.jsx

- 270: `'جاري الحفظ...'` -> `'جارٍ الحفظ...'`  (ADM-029)
- 283: `مشفرة وخاضعة لسجل التدقيق` -> `تخضع لسجل العمليات`  (ADM-067)

## pages/admin/AdminPaymentsPage.jsx

- 489: `طلب يتيم بدون إشعار دفع قيد المراجعة` -> `طلب قيد المراجعة بلا إشعار تحويل`  (ADM-019)
- 492: `هذا الطلب بحالة مراجعة الدفع بدون وجود سجل إشعار دفع معلق. يمكنك إعادة الطلب لمرحلة بانتظار التحويل لفك التعليق.` -> `هذا الطلب قيد المراجعة ولا يوجد له إشعار تحويل. أعده إلى حالة في انتظار التحويل البنكي.`  (ADM-021)
- 495: `إعادة الطلب إلى بانتظار التحويل` -> `إعادة الطلب إلى حالة في انتظار التحويل البنكي`  (ADM-016)
- 336: `ينتهي الحجز: ` -> `ينتهي تثبيت السعر: `  (ADM-037)

## pages/admin/AdminProductFormPage.jsx

- 725: `'يُحسب السعر بـ ج.س تلقائياً من سعر الصرف'` -> `'يُحسب السعر بالجنيه السوداني تلقائياً من سعر الصرف'`  (lint tatweel)
- 725: `يُحسب السعر بالجنيه السوداني تلقائياً من سعر الصرف` -> `يُحسب السعر (ج.س) تلقائياً من سعر الصرف`  (lint tatweel)

## pages/admin/AdminProductsPage.jsx

- 370: ``${selectedIds.length} منتجات`` -> ``المنتجات المحددة (${selectedIds.length})``  (ADM-085)
- 1012: `title="تأكيد حذف الأجهزة المحددة"` -> `title="تأكيد حذف المنتجات المحددة"`  (ADM-086 title consistency)
- 1013: ``هل أنت متأكد من حذف ${selectedIds.length} جهاز محدد نهائياً من المتجر؟ لا يمكن التراجع عن هذا الإجراء.`` -> ``حذف المنتجات المحددة (${selectedIds.length}) من المتجر؟ لا يمكن التراجع عن هذا الإجراء.``  (ADM-086)

## pages/admin/AdminPromotionsPage.jsx

- 50: `>العروض والإعلانات<` -> `>العروض والبنرات<`  (ADM-111 consistency)

## pages/admin/AdminRatesPage.jsx

- 351: ``هل أنت متأكد من تحديث سعر الصرف إلى (1 AED = ${newRateNum.toLocaleString('en-US')} SDG)؟ ${adminAr.rates.confirmRateDesc}`` -> ``تحديث سعر الصرف إلى 1 درهم = ${newRateNum.toLocaleString('en-US')} ج.س؟ ${adminAr.rates.confirmRateDesc}``  (ADM-058)
- 264: `مخطط حركة سعر الصرف (آخر 30 تحديث)` -> `حركة سعر الصرف (آخر 30 تحديثاً)`  (ADM-061)

## pages/admin/AdminRecentPurchasesPage.jsx

- 83: `إخفاء عناصر محددة (بيانات حقيقية ومشفرة فقط)` -> `إخفاء طلبات محددة منه`  (ADM-068)
- 83: `التحكم في شريط المشتريات الأخيرة المكتملة` -> `التحكم في شريط المشتريات الأخيرة`  (ADM-068)
- 97: `خلال الـ 30 يوماً الماضية، بدون أي أسماء أو أرقام هواتف لحماية خصوصية العملاء.` -> `خلال آخر 30 يوماً، دون إظهار أسماء أو أرقام هواتف.`  (ADM-069)
- 149: `خلال الـ 30 يوماً الماضية` -> `خلال آخر 30 يوماً`  (lint tatweel)

## pages/admin/AdminSettingsPage.jsx

- 30: `working_hours: 'السبت - الخميس: 9:00 ص - 9:00 م'` -> `working_hours: ''`  (ADM-095)
- 357: `placeholder="مثال: السبت - الخميس: 9:00 ص - 9:00 م"` -> `placeholder="مثال: من السبت إلى الخميس، من 9:00 ص إلى 9:00 م"`  (ADM-095)
- 39: `'نعتذر، استقبال الطلبات متوقف مؤقتاً وسنعود لاستقبال طلباتكم قريباً.'` -> `'استقبال الطلبات متوقف مؤقتاً. حاول لاحقاً أو اتصل بالمحل.'`  (ADM-094)
- 308: `placeholder="نعتذر، استقبال الطلبات متوقف مؤقتاً وسنعود لاستقبال طلباتكم قريباً."` -> `placeholder="استقبال الطلبات متوقف مؤقتاً. حاول لاحقاً أو اتصل بالمحل."`  (ADM-094)
- 45: `policy_return: 'نظراً لطبيعة الأجهزة المستوردة، يتم الاستلام بعد المعاينة المباشرة.'` -> `policy_return: ''`  (ADM-097)
- 52: `bank_account_name: 'ويكس للتكنولوجيا والتجارة'` -> `bank_account_name: ''`  (ADM-096)
- 432: `placeholder="توصيل سريع لكافة ولايات ومناطق السودان المتاحة."` -> `placeholder="مثال: التوصيل متاح إلى المناطق المفعّلة في مناطق التوصيل."`  (ADM-093)
- 447: `placeholder="ويكس تكنولوجي - وجهتكم الموثوقة لأجهزة اللابتوب والتقنية في السودان."` -> `placeholder="مثال: ويكس تكنولوجي، حواسيب وهواتف وملحقات."`  (ADM-092)
- 483: `ملاحظة إضافية للشحن والتوصيل (اختياري - تظهر في صفحة المنتج والطلب)` -> `ملاحظة التوصيل (اختياري، تظهر في صفحة المنتج والطلب)`  (ADM-101)

## pages/admin/AdminShippingZonesPage.jsx

- 122: `تم إضافة منطقة التوصيل بنجاح` -> `تمت إضافة منطقة التوصيل`  (ADM-079)

## pages/admin/productForm/formLogic.js

- 202: ``تنبيه: هل تقصد «${known}» بدل «${w}»؟`` -> ``هل تقصد «${known}» بدلاً من «${w}»؟``  (ADM-080)
- 219: `يوجد منتج بنفس الاسم تقريباً: «${hit}». هل هذا نسخة مكررة؟` -> `يوجد منتج باسم مشابه: «${hit}». هل هذه نسخة مكررة؟`  (ADM-082)
- 258: `toLocaleString('en-US')} · المخزون` -> `toLocaleString('en-US')} درهم · المخزون`  (ADM-081)

## pages/admin/promotions/promoLogic.js

- 80: `'أدخل رابطاً صحيحاً يبدأ بـ https://'` -> `'أدخل رابطاً صحيحاً يبدأ بالرابط https://'`  (lint tatweel)

## Skipped
- Low items that are not pure typos (clarity, consistency, terminology, register, bidi, near_duplicate, plural, etc.), incl. ADM-131/135/136/146 (DataList test asserts "(10 عنصر)"). ADM-061/080/082/101/114/144/027-029 applied as typos/grammar.
- Storefront src/utils/orderState.js:188 still says "بانتظار التحويل" (storefront fixer scope; storefront-flow.test.jsx asserts it).
