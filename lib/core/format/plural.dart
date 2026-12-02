import '../../l10n/strings.g.dart';
import '../../l10n/tr.dart';

/// Arabic noun forms for counts, read from the shared noun table (docs/copy/plural_nouns.json,
/// generated into lib/l10n/strings.g.dart). 11 and above (including 100) take the accusative
/// singular: "11 جهازًا", "100 جهازًا".
class ArNoun {
  final String zero; // "لا أجهزة"
  final String one; // "جهاز واحد"
  final String two; // "جهازان"
  final String few; // 3-10: "أجهزة"
  final String many; // 11+: "جهازًا"
  const ArNoun(this.zero, this.one, this.two, this.few, this.many);

  /// The noun [base] ("جهاز") from the generated table.
  factory ArNoun.of(String base) {
    final m = kPluralNouns[base]!;
    return ArNoun(m['zero']!, m['one']!, m['two']!, m['few']!, m['many']!);
  }
}

final deviceNoun = ArNoun.of('جهاز');
final pieceNoun = ArNoun.of('قطعة');
final itemNoun = ArNoun.of('عنصر');
final orderNoun = ArNoun.of('طلب');
final hourNoun = ArNoun.of('ساعة');
final dayNoun = ArNoun.of('يوم');
final minuteNoun = ArNoun.of('دقيقة');

/// "لا أجهزة" / "جهاز واحد" / "جهازان" / "3 أجهزة" / "11 جهازًا" / "100 جهازًا".
String countLabel(int n, ArNoun noun) {
  if (n <= 0) return noun.zero;
  if (n == 1) return noun.one;
  if (n == 2) return noun.two;
  if (n <= 10) return '$n ${noun.few}';
  return '$n ${noun.many}';
}

/// Remaining-stock chip text; null when more than two are left (no chip).
String? lowStockLabel(int? qty) => switch (qty) {
      1 => tr('stock.left.1'),
      2 => tr('stock.left.2'),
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

/// Age for "آخر تحديث قبل {ago}": minutes under an hour, hours under a day, days after.
/// After "قبل" the dual takes the genitive ("دقيقتين"), the other forms are the shared ones.
String ageLabel(Duration d) {
  if (d.inMinutes < 60) {
    final m = d.inMinutes < 1 ? 1 : d.inMinutes;
    return m == 2 ? 'دقيقتين' : minutesLabel(m);
  }
  if (d.inHours < 24) {
    return d.inHours == 2 ? 'ساعتين' : hoursLabel(d.inHours);
  }
  return d.inDays == 2 ? 'يومين' : daysLabel(d.inDays);
}
