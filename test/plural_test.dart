import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/format/plural.dart';

void main() {
  // noun -> label function, with the exact expected text at the grammar boundaries.
  final cases = <String, (String Function(int), Map<int, String>)>{
    'جهاز': (
      devicesLabel,
      {
        0: 'لا أجهزة',
        1: 'جهاز واحد',
        2: 'جهازان',
        3: '3 أجهزة',
        10: '10 أجهزة',
        11: '11 جهازًا',
        25: '25 جهازًا',
        100: '100 جهاز',
      }
    ),
    'قطعة': (
      piecesLabel,
      {
        0: 'لا قطع',
        1: 'قطعة واحدة',
        2: 'قطعتان',
        3: '3 قطع',
        10: '10 قطع',
        11: '11 قطعة',
        25: '25 قطعة',
        100: '100 قطعة',
      }
    ),
    'عنصر': (
      elementsLabel,
      {
        0: 'لا عناصر',
        1: 'عنصر واحد',
        2: 'عنصران',
        3: '3 عناصر',
        10: '10 عناصر',
        11: '11 عنصرًا',
        25: '25 عنصرًا',
        100: '100 عنصر',
      }
    ),
    'طلب': (
      ordersLabel,
      {
        0: 'لا طلبات',
        1: 'طلب واحد',
        2: 'طلبان',
        3: '3 طلبات',
        10: '10 طلبات',
        11: '11 طلبًا',
        25: '25 طلبًا',
        100: '100 طلب',
      }
    ),
    'ساعة': (
      hoursLabel,
      {
        0: 'لا ساعات',
        1: 'ساعة واحدة',
        2: 'ساعتان',
        3: '3 ساعات',
        10: '10 ساعات',
        11: '11 ساعة',
        25: '25 ساعة',
        100: '100 ساعة',
      }
    ),
    'يوم': (
      daysLabel,
      {
        0: 'لا أيام',
        1: 'يوم واحد',
        2: 'يومان',
        3: '3 أيام',
        10: '10 أيام',
        11: '11 يومًا',
        25: '25 يومًا',
        100: '100 يوم',
      }
    ),
    'دقيقة': (
      minutesLabel,
      {
        0: 'لا دقائق',
        1: 'دقيقة واحدة',
        2: 'دقيقتان',
        3: '3 دقائق',
        10: '10 دقائق',
        11: '11 دقيقة',
        25: '25 دقيقة',
        100: '100 دقيقة',
      }
    ),
  };

  for (final e in cases.entries) {
    test('plural table: ${e.key}, n = 0..25 and 100', () {
      final (fn, exact) = e.value;
      exact.forEach((n, text) => expect(fn(n), text, reason: '${e.key} $n'));
      // Every n in 0..25 and 100 yields a non-empty label, and the digits appear only from 3 up.
      for (final n in [for (var i = 0; i <= 25; i++) i, 100]) {
        final s = fn(n);
        expect(s, isNotEmpty);
        expect(s.contains('$n'), n >= 3, reason: '${e.key} $n -> $s');
      }
    });
  }

  test('low stock chip text only for 1 and 2', () {
    expect(lowStockLabel(1), 'متبقٍّ جهاز واحد');
    expect(lowStockLabel(2), 'متبقٍّ جهازان');
    for (final n in [null, 0, 3, 10]) {
      expect(lowStockLabel(n), isNull);
    }
  });
}
