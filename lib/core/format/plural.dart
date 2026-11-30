/// Arabic noun forms for counts. [one] is also the bare singular used for 100 and above.
class ArNoun {
  final String one; // 1: "جهاز واحد"
  final String two; // 2: "جهازان"
  final String few; // 3-10: plural, "أجهزة"
  final String many; // 11-99: accusative singular, "جهازًا"
  final String bare; // 100+: genitive singular, "جهاز"
  const ArNoun(this.one, this.two, this.few, this.many, this.bare);
}

const deviceNoun = ArNoun('جهاز واحد', 'جهازان', 'أجهزة', 'جهازًا', 'جهاز');
const pieceNoun = ArNoun('قطعة واحدة', 'قطعتان', 'قطع', 'قطعة', 'قطعة');
const itemNoun = ArNoun('عنصر واحد', 'عنصران', 'عناصر', 'عنصرًا', 'عنصر');
const orderNoun = ArNoun('طلب واحد', 'طلبان', 'طلبات', 'طلبًا', 'طلب');
const hourNoun = ArNoun('ساعة واحدة', 'ساعتان', 'ساعات', 'ساعة', 'ساعة');
const dayNoun = ArNoun('يوم واحد', 'يومان', 'أيام', 'يومًا', 'يوم');
const minuteNoun = ArNoun('دقيقة واحدة', 'دقيقتان', 'دقائق', 'دقيقة', 'دقيقة');

/// "لا أجهزة" / "جهاز واحد" / "جهازان" / "3 أجهزة" / "11 جهازًا" / "100 جهاز".
/// Digits are Western; no thousands grouping below 1000.
String countLabel(int n, ArNoun noun) {
  if (n <= 0) return 'لا ${noun.few}';
  if (n == 1) return noun.one;
  if (n == 2) return noun.two;
  if (n <= 10) return '$n ${noun.few}';
  if (n < 100) return '$n ${noun.many}';
  return '$n ${noun.bare}';
}

/// Remaining-stock chip text; null when more than two are left (no chip).
String? lowStockLabel(int? qty) => switch (qty) {
      1 => 'متبقٍّ جهاز واحد',
      2 => 'متبقٍّ جهازان',
      _ => null,
    };

/// Arabic count phrases. 0 / 1 / 2 / 3–10 / 11+ forms.
String _forms(
    int n, String zero, String one, String two, String few, String many) {
  if (n <= 0) return zero;
  if (n == 1) return one;
  if (n == 2) return two;
  if (n <= 10) return few.replaceAll('{n}', '$n');
  return many.replaceAll('{n}', '$n');
}

/// "لا أجهزة" / "جهاز واحد" / "جهازان" / "3 أجهزة" / "11 جهازًا"
String devicesLabel(int n) => countLabel(n, deviceNoun);

/// "لا نتائج" / "نتيجة واحدة" / "نتيجتان" / "3 نتائج" / "11 نتيجة"
String resultsLabel(int n) =>
    _forms(n, 'لا نتائج', 'نتيجة واحدة', 'نتيجتان', '{n} نتائج', '{n} نتيجة');

/// "قطعة واحدة" / "قطعتان" / "3 قطع" / "11 قطعة"
String piecesLabel(int n) => countLabel(n, pieceNoun);

/// "+2 أجهزة أخرى" style for order cards: n is the number of OTHER devices.
String otherDevicesLabel(int n) => _forms(
    n, '', 'جهاز آخر', 'جهازان آخران', '{n} أجهزة أخرى', '{n} جهازًا آخر');

/// "لا منتجات" / "منتج واحد" / "منتجان" / "3 منتجات" / "11 منتجًا"
String itemsLabel(int n) =>
    _forms(n, 'لا منتجات', 'منتج واحد', 'منتجان', '{n} منتجات', '{n} منتجًا');

/// "يوم واحد" / "يومان" / "3 أيام" / "11 يومًا"
String daysLabel(int n) => countLabel(n, dayNoun);

/// "لا عناصر" / "عنصر واحد" / "عنصران" / "3 عناصر" / "11 عنصرًا"
String elementsLabel(int n) => countLabel(n, itemNoun);

/// "لا طلبات" / "طلب واحد" / "طلبان" / "3 طلبات" / "11 طلبًا"
String ordersLabel(int n) => countLabel(n, orderNoun);

/// "لا ساعات" / "ساعة واحدة" / "ساعتان" / "3 ساعات" / "11 ساعة"
String hoursLabel(int n) => countLabel(n, hourNoun);

/// "لا دقائق" / "دقيقة واحدة" / "دقيقتان" / "3 دقائق" / "11 دقيقة"
String minutesLabel(int n) => countLabel(n, minuteNoun);
