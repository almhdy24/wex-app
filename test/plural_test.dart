import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/format/plural.dart';
import 'package:wex_app/l10n/tr.dart';

void main() {
  // Mirror of wex-web docs/copy/plural_table.json (the shared reference), n = 0..25 and 100.
  final table =
      (jsonDecode(File('test/fixtures/plural_table.json').readAsStringSync())
              as Map<String, dynamic>)
          .map((k, v) => MapEntry(k, Map<String, String>.from(v as Map)));
  final fns = <String, String Function(int)>{
    'جهاز': devicesLabel,
    'قطعة': piecesLabel,
    'عنصر': elementsLabel,
    'طلب': ordersLabel,
    'ساعة': hoursLabel,
    'يوم': daysLabel,
    'دقيقة': minutesLabel,
  };

  test('the table covers exactly the seven nouns', () {
    expect(table.keys.toSet(), fns.keys.toSet());
  });

  for (final e in fns.entries) {
    test('plural table: ${e.key}, n = 0..25 and 100', () {
      final rows = table[e.key]!;
      expect(rows.length, 27, reason: '0..25 and 100');
      rows.forEach((n, text) =>
          expect(e.value(int.parse(n)), text, reason: '${e.key} $n'));
    });
  }

  test('the web copy of the table, when present, is identical', () {
    final f = File(
        '${Platform.environment['HOME']}/projects/wex-web/docs/copy/plural_table.json');
    if (!f.existsSync()) return;
    expect(jsonDecode(f.readAsStringSync()),
        jsonDecode(File('test/fixtures/plural_table.json').readAsStringSync()));
  });

  test('low stock chip text only for 1 and 2', () {
    expect(lowStockLabel(1), tr('stock.left.1'));
    expect(lowStockLabel(2), tr('stock.left.2'));
    for (final n in [null, 0, 3, 10]) {
      expect(lowStockLabel(n), isNull);
    }
  });
}
