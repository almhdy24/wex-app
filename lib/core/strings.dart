import '../l10n/tr.dart';
import 'format/plural.dart' show ageLabel;
import 'utils/formatters.dart';

/// All user-facing Arabic copy, centralized. Modern Standard Arabic, warm,
/// Sudanese-friendly. Keep short and consistent.
abstract final class Ar {
  // Brand
  static const appName = 'ويكس تكنولوجي';
  static const splashTagline = 'لابتوب وهواتف وملحقات';

  // Nav
  static const navHome = 'الرئيسية';
  static const navStore = 'المتجر';
  static const navOrders = 'طلباتي';
  static const navAccount = 'حسابي';

  // Home
  static String get searchHint => tr('home.search.hint');
  static String get seeAll => tr('common.viewAll');
  static const sectionNewest = 'أحدث الأجهزة';
  static const catLaptops = 'الحواسيب';
  static const catPhones = 'الهواتف';
  static const catAccessories = 'الملحقات';
  static const notFoundTitle = 'لم تجد ما تبحث عنه؟';
  static const notFoundBody =
      'راسلنا على واتساب ونساعدك في إيجاد الجهاز المناسب.';
  static String get contactWhatsapp => tr('home.request.cta');
  static const callStore = 'اتصل بالمحل';
  static const openMaps = 'الموقع على الخريطة';

  // Product
  static const condNew = 'جديد';
  static const condUsed = 'مستعمل مستورد';
  static const gradeA = 'حالة ممتازة';
  static const gradeB = 'حالة جيدة جدًا';
  static const gradeC = 'حالة جيدة';
  static const lowStock = 'كمية محدودة';
  static const outOfStock = 'غير متوفر';
  static String get specs => tr('product.section.specs');
  static String get pickupDelivery => tr('product.section.pickup');
  static const compatible = 'ملحقات متوافقة';
  static const similar = 'أجهزة مشابهة';
  static String get addToCart => tr('product.addToCart');
  static String get added => tr('cart.added');
  static String get viewCart => tr('cart.view');
  static const orderNow = 'اطلب الآن';
  static String get whatsappInquiry => tr('product.ask');
  static String get share => tr('product.share');
  static const compare = 'مقارنة';
  static const priceMayChange = 'السعر قابل للتغيير حتى تأكيد الطلب.';

  // Cart
  static const cart = 'السلة';
  static const cartEmpty = 'السلة فارغة';
  static const cartEmptyCta = 'تصفّح الأجهزة';
  static const subtotal = 'المجموع الفرعي';
  static const discountLine = 'خصم الطلب من التطبيق';
  static const deliveryLater = 'رسوم التوصيل تُحسب في الخطوة التالية';
  static const total = 'الإجمالي';
  static const youSave = 'وفّرت';
  static const continueLabel = 'متابعة';
  static const removed = 'تم حذف المنتج';
  static const undo = 'تراجع';

  // Checkout
  static const checkout = 'إتمام الطلب';
  static const stepCart = 'السلة';
  static const stepCheckout = 'إتمام الطلب';
  static const stepDone = 'تم';
  static const receiveMethod = 'طريقة الاستلام';
  static const pickup = 'الاستلام من المحل';
  static const pickupFree = 'مجانًا';
  static const delivery = 'التوصيل';
  static const deliveryByArea = 'حسب المنطقة';
  static const deliveryArea = 'منطقة التوصيل';
  static const chooseArea = 'اختر المنطقة';
  static const deliveryAddress = 'عنوان التوصيل بالتفصيل';
  static const phoneLabel = 'رقم الهاتف (واتساب)';
  static const phoneHint = '09XXXXXXXX';
  static const notesOptional = 'ملاحظات (اختياري)';
  static const confirmOrder = 'تأكيد الطلب';
  static const ordersClosed = 'استقبال الطلبات متوقف مؤقتًا.';

  // Order / success
  static const orderCreated = 'تم استلام طلبك';
  static const orderConfirmHint =
      'ثبّتنا لك السعر. حوّل المبلغ وارفع إشعار التحويل.';
  static const uploadProof = 'رفع إشعار التحويل';
  static const reupload = 'إعادة رفع الإشعار';
  static const proofUploaded = 'تم رفع إشعار التحويل';
  static const underReview = 'إشعارك قيد المراجعة، نؤكد الطلب بعد التحقق.';
  static const confirmed = 'تم تأكيد طلبك.';
  static const transferAccount = 'حساب التحويل';
  static const copied = 'تم النسخ';
  static const orderPath = 'مسار الطلب';
  static const reorder = 'أعد الطلب بالسعر الحالي';
  static const lockExpired = 'انتهت مهلة تثبيت السعر لهذا الطلب.';

  // Account
  static const myAccount = 'حسابي';
  static const sectionOrders = 'طلباتي';
  static const sectionSupport = 'الدعم والسياسات';
  static const notifications = 'الإشعارات';
  static const notifSettings = 'إعدادات الإشعارات';
  static const faq = 'الأسئلة الشائعة';
  static const terms = 'الشروط والأحكام';
  static const privacy = 'سياسة الخصوصية';
  static const returns = 'سياسة المعاينة والاسترداد';
  static const contactUs = 'تواصل معنا';
  static const policyFallbackTitle = 'الصفحة';
  static const policyLoadFailed =
      'تعذّر تحميل الصفحة. تحقق من الاتصال وحاول مرة أخرى.';
  static const back = 'رجوع';
  static const pageLastUpdated = 'آخر تحديث';
  static const pageEffectiveFrom = 'ساري من';
  static const pageDeleteMyAccount = 'حذف حسابي';
  static const pageLangArabic = 'العربية';
  static const pageLangEnglish = 'English';
  static const deliveryPage = 'التوصيل والاستلام';
  static const aboutPage = 'من نحن';
  static const logout = 'تسجيل الخروج';
  static const signedOut = 'سجّل الدخول للطلب والمتابعة';
  static const signIn = 'تسجيل الدخول';

  // Login
  static const loginTitle = 'أهلًا بك في ويكس';
  static const loginSubtitle = 'سجّل دخولك لتطلب وتتابع طلباتك';
  static const googleContinue = 'المتابعة بحساب Google';
  static const emailLogin = 'أو ادخل بالبريد الإلكتروني';
  static const emailHint = 'بريدك الإلكتروني';
  static const sendCode = 'أرسل الرمز';
  static const verifyTitle = 'أدخل رمز التحقق';
  static const resendIn = 'إعادة الإرسال خلال';
  static const resend = 'إعادة إرسال الرمز';
  static const nameHint = 'اسمك الكامل';
  static const confirmLogin = 'تأكيد الدخول';
  static const termsNote = 'بالمتابعة، تقبل الشروط والأحكام وسياسة الخصوصية';

  // Common
  static String get retry => tr('err.retry');

  /// Screen-level error states: the owner's wording.
  static String get retryNow => tr('err.retryNow');
  static const loadError = 'تعذّر التحميل. حاول مرة أخرى.';
  static const loadErrorFull =
      'تعذّر التحميل. تحقّق من الاتصال وحاول مرة أخرى.';
  static String get noResults => tr('search.empty.title');
  static const cancel = 'إلغاء';

  // Store / filters
  static const filterAll = 'الكل';
  static const filterLaptops = 'حواسيب';
  static const filterPhones = 'هواتف';
  static const filterAccessories = 'ملحقات';
  static const sortNewest = 'الأحدث';
  static const sortPriceAsc = 'الأقل سعرًا';
  static const sortPriceDesc = 'الأعلى سعرًا';
  static const sortBy = 'ترتيب حسب';

  /// Arabic plural forms: 0 / نتيجة واحدة / نتيجتان / 3–10 نتائج / 11+ نتيجة.
  static String results(int n) {
    if (n <= 0) return 'لا توجد نتائج';
    if (n == 1) return 'نتيجة واحدة';
    if (n == 2) return 'نتيجتان';
    if (n <= 10) return '$n نتائج';
    return '$n نتيجة';
  }

  // Orders list / detail
  static String get ordersSignedOut => tr('orders.guest.title');
  static const ordersLoadError = 'تعذّر تحميل الطلبات';
  static const ordersEmpty = 'لا توجد طلبات بعد';
  static String get stPending => tr('order.status.awaiting_payment');
  static const stReview = 'قيد المراجعة';
  static const stConfirmed = 'تم التأكيد';
  static String get stCompleted => tr('order.status.delivered');
  static String get stCancelled => tr('order.status.cancelled');
  static String get stExpired => tr('order.status.expired');
  static const orderDetails = 'تفاصيل الطلب';
  static const orderLoadError = 'تعذّر تحميل الطلب';
  static const uploadFailed = 'تعذّر رفع الإشعار';
  static const reorderFailed = 'تعذّر إعادة الطلب';
  static const lockHeading = 'السعر مثبّت، أكمل التحويل خلال';
  static const discount = 'الخصم';
  static const deliveryFee = 'رسوم التوصيل';
  static const accountCopied = 'تم نسخ رقم الحساب';

  // Notifications / content / push prefs
  static const markAllRead = 'تعليم الكل كمقروء';
  static const notifEmpty = 'لا توجد إشعارات';
  static const pageFallbackTitle = 'صفحة المتجر';
  static const pageMissing = 'هذه الصفحة غير متوفرة حاليًا.';
  static const pushTitle = 'إشعارات التطبيق';
  static const prefOrders = 'تحديثات الطلبات';
  static const prefPayments = 'تحديثات الدفع';
  static const prefPrices = 'تنبيهات الأسعار';
  static const prefOffers = 'العروض والإعلانات';
  static const testSent = 'تم إرسال إشعار تجريبي';
  static const sendTest = 'إرسال إشعار تجريبي';

  // Errors / validation / misc UI
  static const verifyCodeLen = 'الرمز مكوّن من 6 أرقام';
  static String verifySentTo(String email) => 'أرسلنا الرمز إلى\n$email';
  static String resendCountdown(int s) => '$resendIn ${_secondsAr(s)}';
  static String _secondsAr(int s) {
    if (s == 1) return 'ثانية واحدة';
    if (s == 2) return 'ثانيتين';
    if (s >= 3 && s <= 10) return '$s ثوانٍ';
    return '$s ثانية';
  }

  static const googleFailed =
      'تعذّر تسجيل الدخول عبر Google. جرّب البريد الإلكتروني.';
  static const invalidEmail = 'أدخل بريدًا إلكترونيًا صحيحًا';
  static const connectFailed = 'تعذّر الاتصال. حاول مرة أخرى.';
  static const orWord = 'أو';
  static const invalidPhone = 'أدخل رقم هاتف سوداني صحيح، مثل 0912345678';
  static const pickZone = 'اختر منطقة التوصيل';
  static const addressNeeded = 'أدخل عنوان التوصيل بالتفصيل';
  static const orderFailed = 'تعذّر إنشاء الطلب. حاول مرة أخرى.';
  static const ordersPausedTitle = 'الطلبات متوقفة مؤقتًا';
  static const zonesLoadError = 'تعذّر تحميل مناطق التوصيل';
  static const contactHeading = 'التواصل';
  static String lockNoticeHours(String hours) =>
      'بعد التأكيد يبقى السعر ثابتًا $hours لتكمل التحويل';
  static const deviceDetails = 'تفاصيل الجهاز';
  static const deviceLoadError = 'تعذّر تحميل الجهاز';
  static const description = 'الوصف';
  static const showLess = 'عرض أقل';
  static const showMore = 'عرض المزيد';
  static String waProductInquiry(String name) =>
      'مرحبًا، أريد الاستفسار عن: $name';
  static const waLooking = 'مرحبًا، أبحث عن جهاز.';
  static const storeHeading = 'المتجر';
  static const whatsappLabel = 'واتساب';
  static const mapLabel = 'الخريطة';
  static const productsLoadError = 'تعذّر تحميل المنتجات';
  static const cartEmptyBody = 'أضف أجهزة إلى سلتك وتابع الطلب بسهولة.';
  static String versionLine(String v) => '$appName · الإصدار $v';
  static const condOpenBox = 'علبة مفتوحة';
  static const condRefurb = 'مجدد';
  static const chPayments = 'تحديثات الدفع';
  static const chOrders = 'تحديثات الطلبات';
  static const chOffers = 'العروض';
  static const serverUnexpected = 'استجابة غير متوقعة من الخادم';
  static String get unexpectedError => tr('err.generic');

  // Order success
  static const orderNumberLabel = 'رقم الطلب';
  static const shareWhatsapp = 'مشاركة عبر واتساب';
  static String shareOrderText(String n) =>
      'طلبي من ويكس تكنولوجي، رقم الطلب: ${isolate(n)}';
  static const nextStep = 'الخطوة التالية';

  // Product details (Round 2)
  static const inStock = 'متوفر';
  static const priceLabel = 'السعر';
  static const allSpecs = 'كل المواصفات';

  // Cart (Round 2)
  static String discountPercent(int pct) => 'خصم ${formatPercent(pct)}';
  static const completeSetup = 'أكمل جهازك';
  static const orderSummary = 'ملخص الطلب';
  static const itemsWord = 'منتجات';

  static String orderWaText(String n) => 'مرحبًا، بخصوص طلبي رقم $n';

  // Round 3 — orders list
  static const ordersAll = 'الكل';
  static String get ordersProcessing => tr('order.status.preparing');
  static const ordersActiveHero = 'طلباتك النشطة';
  static String ordersActiveCount(int n) => n == 0
      ? 'لا توجد طلبات نشطة'
      : (n == 1 ? 'طلب واحد قيد المتابعة' : '$n طلبات قيد المتابعة');
  static const completeTransfer = 'أكمل التحويل';
  static String get orderContactWa => tr('home.request.cta');
  static const orderAgain = 'اطلب مجددًا';
  static String get browseStore => tr('cart.empty.cta');
  static String itemsChip(int n) => n == 1
      ? 'قطعة واحدة'
      : (n == 2 ? 'قطعتان' : (n <= 10 ? '$n قطع' : '$n قطعة'));
  static String lockLeft(String t) => 'يتبقى $t';
  static const ordersEmptyTitle = 'لا توجد طلبات بعد';
  static const ordersEmptyBody = 'اختر جهازك الأول وسنتولى الباقي.';
  static const ordersFilterEmpty = 'لا توجد طلبات في هذا التصنيف';

  // Round 3 — checkout sheet
  static const payMethod = 'وسيلة الدفع';
  static const bankTransfer = 'تحويل بنكي';
  static const bankTransferNote = 'ارفع إشعار التحويل بعد تأكيد الطلب';
  static String priceLockBadge(String d) => 'تثبيت السعر $d';
  static const confirmPickupBank = 'تأكيد الطلب · تحويل بنكي';
  static const confirmDeliveryBank = 'تأكيد الطلب والتوصيل · تحويل بنكي';
  static const close = 'إغلاق';
  static const workingHoursLabel = 'ساعات العمل';

  // Failures (typed error copy; the server message wins when it sends one)
  static String get failNetwork => tr('err.offline');
  static String get failTimeout => tr('err.timeout');
  static String get failUnauthorized => tr('err.unauth');
  static const failInactive = 'هذا الحساب غير مفعّل. تواصل مع المحل.';
  static const failForbidden = 'لا تملك صلاحية لهذا الإجراء.';
  static const failNotFound = 'لم نجد ما طلبته.';
  static const failConflict = 'تغيّرت الحالة. حدّث الصفحة وحاول مرة أخرى.';
  static const failIdempotency =
      'تم إرسال هذا الطلب من قبل. راجع طلباتك قبل المحاولة مجددًا.';
  static String get failRate => tr('err.rate');
  static const failMail = 'تعذّر إرسال رمز التحقق الآن. حاول بعد قليل.';
  static String get failServer => tr('err.server');
  static String get failValidation => tr('err.validation');
  static const referenceLabel = 'رقم المرجع';
  static const copyReference = 'نسخ المرجع';
  static String failRateIn(int seconds) =>
      'محاولات كثيرة. حاول بعد ${_secondsAr(seconds)}.';

  // Toast / offline
  static const toastClose = 'إغلاق التنبيه';
  static String get netOffline => tr('net.offline');
  static String get netLimited => tr('net.limited');
  static String get netSlow => tr('net.slow');
  static String lastUpdated(Duration age) =>
      tr('net.lastUpdated', {'ago': ageLabel(age)});
  static String get netServerBusy => tr('net.serverBusy');
  static String get orderUnavailable => tr('notify.orderUnavailable');
  static String get notFoundPageTitle => tr('err.notFound.title');
  static String get notFoundPageBody => tr('err.notFound.body');
  static String get notFoundPageCta => tr('err.notFound.cta');
  static String get offlineRetry => tr('err.retry');
  static const referenceCopied = 'تم نسخ رقم المرجع';
  // Error details sheet (Round C 4.5): the toast never shows the reference id, this sheet does.
  static String get errDetails => tr('err.details');
  static String get errSheetTitle => tr('err.sheet.title');
  static String get errSheetHint => tr('err.sheet.hint');
  static String get copyNumber => tr('err.copyRef');
  static String get sendSupport => tr('err.sendSupport');
  static const platformAndroid = 'أندرويد';
  static const platformIos = 'آيفون';
  static String supportMessage(
          {required String ref,
          required String version,
          required String platform,
          required String time}) =>
      tr('err.support.msg',
          {'ref': ref, 'version': version, 'platform': platform, 'time': time});
  static const notificationsSaveFailed = 'تعذّر حفظ الإعداد. حاول مجددًا.';

  // Auth flow
  static const otpInvalid =
      'الرمز غير صحيح أو منتهي الصلاحية. تحقق منه أو اطلب رمزًا جديدًا.';
  static const otpTooMany = 'تجاوزت عدد المحاولات المسموحة. اطلب رمزًا جديدًا.';
  static const otpResent = 'أرسلنا رمزًا جديدًا';
  static const nameNeeded = 'أدخل اسمك لإكمال إنشاء الحساب';
  static const sessionExpiredTitle = 'انتهت جلستك';
  static const sessionExpiredBody = 'سجّل الدخول مرة أخرى وتكمل من حيث توقفت.';
  static const loginAgain = 'تسجيل الدخول';
  static const notNow = 'لاحقًا';
  static const loginNeededNotifications = 'سجّل الدخول لعرض إشعاراتك';
  static const loginNeededCheckout = 'سجّل الدخول لإتمام الطلب';

  // App gate
  static const updateRequiredTitle = 'يلزم تحديث التطبيق';
  static const updateRequiredBody =
      'هذا الإصدار لم يعد مدعومًا. حدّث التطبيق للمتابعة.';
  static String get updateNow => tr('update.now');
  static String get updateSheetTitle => tr('update.sheet.title');
  static String get updateSheetBody => tr('update.sheet.body');
  static String get updateSheetBodyStrong => tr('update.sheet.bodyStrong');
  static String get updateDownloading => tr('update.downloading');
  static String updateDownloadingPct(int percent) =>
      tr('update.downloadingPct', {'percent': percent});
  static String get updateDownloaded => tr('update.downloaded');
  static String get updateRestart => tr('update.restart');
  static String get updateCheck => tr('update.check');
  static String get updateChecking => tr('update.checking');
  static String get updateUpToDate => tr('update.upToDate');
  static String get updateFailed => tr('update.failed');
  static const maintenanceTitle = 'المتجر في صيانة';
  static String get maintenanceRetry => tr('err.retry');

  // Theme setting
  static const appearance = 'المظهر';
  static String get whatsappFallback => tr('checkout.whatsappFallback');
  static String get whatsappHint => tr('checkout.whatsappHint');
  static String get uploadPreparing => tr('upload.preparing');
  static String uploadProgress(int percent) =>
      tr('upload.progress', {'percent': percent});
  static String get uploadRetry => tr('upload.retry');
  static String get uploadKept => tr('upload.kept');
  static String get dataSaver => tr('account.dataSaver');
  static String get dataSaverHint => tr('account.dataSaver.hint');
  static const themeSystem = 'حسب النظام';
  static const themeLight = 'فاتح';
  static const themeDark = 'داكن';

  // Wishlist
  static const wishlist = 'المفضلة';
  static const wishlistEmptyTitle = 'لا توجد أجهزة في المفضلة';
  static const wishlistEmptyBody = 'اضغط على القلب في أي جهاز لحفظه هنا.';
  static const wishlistGuestNote = 'سجّل الدخول لحفظ المفضلة على حسابك.';
  static const wishlistLoadError = 'تعذّر تحميل المفضلة';
  static const wishlistFull = 'المفضلة ممتلئة. أزل جهازًا لإضافة غيره.';
  static String wishlistAdd(String name) => 'أضف $name إلى المفضلة';
  static String wishlistRemove(String name) => 'أزل $name من المفضلة';
  static String wishlistMerged(int n) => 'تمت إضافة $n إلى مفضلتك';
  static String wishlistMergeProgress(int added, int left) =>
      'تمت إضافة $added، تبقّى $left';

  // Compare
  static const compareTitle = 'مقارنة الأجهزة';
  static const compareAdd = 'أضف إلى المقارنة';
  static const compareRemove = 'أزل من المقارنة';
  static const compareFull =
      'يمكن مقارنة 3 أجهزة كحد أقصى. أزل جهازًا لإضافة غيره.';
  static const compareNeedTwo = 'اختر جهازين على الأقل للمقارنة.';
  static const compareReady = 'جاهز للمقارنة';
  static const compareClear = 'مسح المقارنة';
  static const compareOnlyDiff = 'إظهار الاختلافات فقط';
  static const compareDifferent = 'مختلف';
  static const compareNoDiff = 'لا توجد اختلافات في المواصفات المعروضة.';
  static const compareLoadError = 'تعذّر تحميل المقارنة';
  static const compareCheapest = 'الأقل سعرًا';
  static String compareTrayLabel(int n) => 'المقارنة، $n من 3 أجهزة';
  static String get compareBarPickOne => tr('compare.bar.pickOne');
  static String compareBarCta(int n) => '${tr('compare.bar.cta')} ($n)';
  static String get compareDiffOnly => tr('compare.diffOnly');
  static String get compareEmptyTitle => tr('compare.empty.title');
  static String get compareEmptyCta => tr('compare.empty.cta');
  static String get compareAddToCart => tr('compare.addToCart');
  static String get compareRemoveColumn => tr('compare.remove');
  static String get compareMissingValue => tr('compare.missing');
  static String get compareConditionRow => tr('product.section.condition');
  static String compareRemoveItem(String name) => 'أزل $name من المقارنة';

  // Search and filters
  static const searchRecent = 'عمليات البحث الأخيرة';
  static const searchClearRecent = 'مسح السجل';
  static String searchRemoveRecent(String t) => 'احذف $t من السجل';
  static String searchFor(String t) => 'ابحث عن $t';
  static const searchBrandPrefix = 'الماركة';
  static const searchClose = 'إغلاق البحث';
  static const searchClearText = 'مسح النص';
  static String get searchNoResultsTitle => tr('search.empty.title');
  static String get searchNoResultsBody => tr('search.empty.body');
  static const browseCategories = 'تصفّح الأقسام';
  static String waLookingFor(String t) => 'مرحبًا، أبحث عن: $t';
  static const filterTitle = 'تصفية النتائج';
  static const filterShow = 'عرض النتائج';
  static const filterClearAll = 'إزالة الكل';
  static const filterButton = 'تصفية';
  static String filterButtonCount(int n) => 'تصفية ($n)';
  static const filterCondition = 'الحالة';
  static const filterBrand = 'الماركة';
  static const filterPrice = 'السعر (ج.س)';
  static const filterFrom = 'من';
  static const filterTo = 'إلى';
  static const filterInStock = 'المتوفر فقط';
  static const filterFacetsLoading = 'جارٍ تحميل خيارات التصفية';
  static const filterFacetsError = 'تعذّر تحميل خيارات التصفية الإضافية.';
  static String facetOption(String label, int count) => '$label ($count)';
  static String activeFilterRemove(String label) => 'أزل تصفية $label';
  static const activeFilterClearAll = 'مسح التصفية';
  static String priceRangeLabel(String? min, String? max) {
    if (min != null && max != null) return '$min - $max';
    if (min != null) return 'من $min';
    return 'حتى ${max ?? ''}';
  }

  static const sortFeatured = 'المختارة أولًا';
  static const loadMoreError = 'تعذّر تحميل المزيد.';
  static const catalogTitle = 'المتجر';

  // Product screen
  static const gradeTitle = 'درجة حالة الجهاز';
  static const gradeTapHint = 'اضغط لمعرفة المقصود بالدرجة';
  static String supportLine(String period) => 'الدعم بعد البيع: $period';
  static String get includedItems => tr('product.section.included');
  static String shareProduct(String name) => 'مشاركة $name';
  static const linkCopied = 'تم نسخ رابط الجهاز';
  static const alertLoginTitle = 'سجّل الدخول لتفعيل التنبيه';
  static const alertLoginBody =
      'نحتاج حسابك لنرسل لك إشعارًا عند توفر الجهاز أو انخفاض سعره.';
  static const alertCreated = 'سنخبرك عند التغيير';
  static const alertRemoved = 'تم إلغاء التنبيه';
  static const alertCancel = 'إلغاء التنبيه';
  static const alertBackInStock = 'أخبرني عند توفره';
  static const alertPriceDrop = 'أخبرني عند انخفاض السعر';
  static String get recentlyViewed => tr('home.sections.recent');
  static String get homeCategories => tr('home.sections.categories');
  static String get homeLatest => tr('home.sections.latest');
  static String get homeRequestTitle => tr('home.request.title');
  static String get homeRequestBody => tr('home.request.body');
  static String get alertChip => tr('product.alert');
  static String get compareChip => tr('product.compare');
  static String get shareChip => tr('product.share');
  static String get sectionCondition => tr('product.section.condition');
  static String get sectionSpecs => tr('product.section.specs');
  static String get sectionHowTo => tr('product.section.howto');
  static String get sectionPickup => tr('product.section.pickup');
  static const sectionRelated = 'منتجات ذات صلة';
  static String get saleNote => tr('product.saleNote');
  static String get returnNote => tr('product.returnNote');
  static String get returnWindow => tr('policy.returnWindow');
  static String get refundMethod => tr('policy.refundMethod');
  static String get howTo1 => tr('product.howto.1');
  static String get howTo2 => tr('product.howto.2');
  static String get howTo3 => tr('product.howto.3');
  static String get howTo4 => tr('product.howto.4');
  static String get askWhatsapp => tr('product.ask');
  static String recentItemLabel(String name) => 'فتح $name';
  static const specGroupsAll = 'كل المواصفات';

  // Coupon
  static const couponLabel = 'كوبون الخصم';
  static const couponHint = 'أدخل رمز الكوبون';
  static const couponApply = 'تطبيق';
  static const couponRemove = 'إزالة الكوبون';
  static const couponEmpty = 'أدخل رمز الكوبون';
  static const couponInvalid = 'هذا الكوبون غير صالح.';
  static const couponUnavailable = 'تعذّر التحقق من الكوبون. حاول مرة أخرى.';
  static String couponApplied(String code) => 'تم تطبيق الكوبون $code';
  static String couponLine(String code) => 'خصم الكوبون ${isolate(code)}';

  // Checkout
  static const orderNotesHint = 'أي تفاصيل تساعدنا في تجهيز الطلب';
  static String notesCounter(int used) => '$used / 500';
  static const openOrdersTitle = 'لديك طلبات غير مكتملة';
  static const goToOrders = 'عرض طلباتي';
  static const idempotencyTitle = 'تم إرسال هذا الطلب من قبل';
  static const checkoutOrdersPausedBody = 'حاول مرة أخرى لاحقًا.';
  static const zonesLoadErrorRetry =
      'تعذّر تحميل مناطق التوصيل. حاول مرة أخرى.';
  static String zoneOption(String name, String fee) => '$name، $fee';
  static String appDiscountLine(String pct) => 'خصم التطبيق $pct';
  static String orderSummaryItems(String items) => 'ملخص الطلب · $items';
  static const confirmDelivery = 'تأكيد الطلب والتوصيل';

  // Orders (share, reorder, timeline)
  static const shareOrderHeading = 'طلبي من ويكس تكنولوجي';
  static const orderStatusLabel = 'الحالة';
  static const shareOrder = 'مشاركة ملخص الطلب';
  static const reorderUsed = 'تم إرسال طلب الإعادة من قبل. راجع طلباتك.';
  static const timelineHeading = 'مسار الطلب';
  static const timelineDone = 'تمت';
  static const timelineCurrent = 'الحالية';
  static const timelineUpcoming = 'قادمة';
  static const timelineFailed = 'انتهت هنا';
  static String timelineStepLabel(String label, String state) =>
      'الخطوة: $label، $state';

  // Account: deletion, export, policies
  static const deleteAccount = 'حذف الحساب';
  static const deleteAccountTitle = 'حذف حسابك';
  static const deleteIntroLead = 'قبل أن تتابع، هذا ما سيحدث:';
  static const deletePoint1 = 'نحذف بيانات حسابك الشخصية بعد فترة سماح.';
  static const deletePoint2 = 'تبقى الطلبات السابقة كسجلات بلا بيانات شخصية.';
  static const deletePoint3 =
      'خلال فترة السماح يمكنك التراجع بتسجيل الدخول مرة أخرى.';
  static const deleteSendCode = 'أرسل رمز التحقق إلى بريدك';
  static const deleteWithGoogle = 'التأكيد عبر Google';
  static String deleteCodeSent(String email) => 'أرسلنا رمز التحقق إلى\n$email';
  static const deleteConfirm = 'تأكيد حذف الحساب';
  static const deleteResend = 'إعادة إرسال الرمز';
  static const deleteRequested = 'تم تسجيل طلب الحذف';
  static String deleteScheduledOn(String date) => 'سيُحذف حسابك في $date.';
  static const deleteScheduledSoon = 'سيُحذف حسابك بعد فترة السماح.';
  static const deleteUndoHint =
      'للتراجع، سجّل الدخول مرة أخرى قبل هذا التاريخ.';
  static const deleteBackToStore = 'العودة إلى المتجر';
  static const deleteGoogleFailed =
      'تعذّر التأكيد عبر Google. جرّب رمز البريد الإلكتروني.';
  static String deletionPendingBanner(String date) =>
      'حسابك مجدول للحذف في $date';
  static const deletionCancel = 'إلغاء الحذف';
  static const deletionCancelled = 'تم إلغاء طلب الحذف';
  static const exportData = 'تصدير بياناتي';
  static const exportReadyTitle = 'بياناتك جاهزة';
  static const exportReadyBody =
      'الملف نص بصيغة JSON يضم بياناتك الشخصية. احتفظ به في مكان آمن.';
  static const exportShare = 'مشاركة الملف';
  static const exportCopy = 'نسخ النص';
  static const exportCopied = 'تم نسخ بياناتك';
  static const exportLoading = 'جارٍ تجهيز بياناتك';
  static const accountDataHeading = 'بياناتك';

  // In-app review
  static const reviewTitle = 'ما رأيك في التطبيق؟';
  static const reviewBody =
      'استلمت طلبك. إن أعجبتك التجربة، قيّم التطبيق في المتجر.';
  static const reviewRate = 'قيّم التطبيق';
  static const compareAdded = 'أُضيف الجهاز إلى المقارنة';
}
