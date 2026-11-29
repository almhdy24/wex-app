import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/format/dates.dart';
import 'package:wex_app/core/format/money.dart';

void main() {
  group('formatOrderNo', () {
    test('trims and isolates as one LTR run', () {
      final s = formatOrderNo('  WEX-261121-ABCD1 ');
      expect(s, '$lri' 'WEX-261121-ABCD1' '$pdi');
      expect(stripIsolates(s), 'WEX-261121-ABCD1');
    });
  });

  group('formatCountdown', () {
    test('mm:ss under an hour', () {
      expect(formatCountdown(const Duration(minutes: 5, seconds: 7)), '05:07');
    });
    test('hh:mm:ss from an hour', () {
      expect(
          formatCountdown(const Duration(hours: 3, minutes: 59, seconds: 59)),
          '03:59:59');
    });
    test('never negative', () {
      expect(formatCountdown(const Duration(seconds: -30)), '00:00');
    });
    test('alwaysHours', () {
      expect(formatCountdown(const Duration(seconds: 61), alwaysHours: true),
          '00:01:01');
    });
  });

  group('stripIsolates', () {
    test('removes every direction isolate', () {
      expect(stripIsolates('$lri' '1,000' '$pdi $rli' 'x' '$pdi'), '1,000 x');
    });
  });
}
