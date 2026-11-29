import 'package:flutter_test/flutter_test.dart';
import 'package:wex_app/core/format/time_ago.dart';

void main() {
  final now = DateTime.utc(2026, 11, 28, 12);
  DateTime ago(Duration d) => now.subtract(d);

  group('timeAgo', () {
    test('now and minutes with Arabic plurals', () {
      expect(timeAgo(now, ago(const Duration(seconds: 10))), 'الآن');
      expect(timeAgo(now, ago(const Duration(minutes: 1))), 'منذ دقيقة');
      expect(timeAgo(now, ago(const Duration(minutes: 2))), 'منذ دقيقتين');
      expect(timeAgo(now, ago(const Duration(minutes: 5))), 'منذ 5 دقائق');
      expect(timeAgo(now, ago(const Duration(minutes: 11))), 'منذ 11 دقيقة');
    });
    test('hours days months', () {
      expect(timeAgo(now, ago(const Duration(hours: 1))), 'منذ ساعة');
      expect(timeAgo(now, ago(const Duration(hours: 2))), 'منذ ساعتين');
      expect(timeAgo(now, ago(const Duration(hours: 10))), 'منذ 10 ساعات');
      expect(timeAgo(now, ago(const Duration(hours: 20))), 'منذ 20 ساعة');
      expect(timeAgo(now, ago(const Duration(days: 3))), 'منذ 3 أيام');
      expect(timeAgo(now, ago(const Duration(days: 12))), 'منذ 12 يومًا');
      expect(timeAgo(now, ago(const Duration(days: 62))), 'منذ شهرين');
    });
  });

  group('dayBucket (Khartoum days)', () {
    test('today / yesterday / older', () {
      expect(dayBucket(now, ago(const Duration(hours: 3))), 'اليوم');
      expect(dayBucket(now, ago(const Duration(days: 1))), 'أمس');
      expect(dayBucket(now, ago(const Duration(days: 5))), 'أقدم');
    });
    test('uses UTC+2 midnight, not UTC', () {
      // 2026-11-28 23:30 UTC is 29 Nov 01:30 Khartoum; 2026-11-28 21:30 UTC is 28 Nov 23:30 Khartoum.
      final n = DateTime.utc(2026, 11, 28, 23, 30);
      expect(dayBucket(n, DateTime.utc(2026, 11, 28, 21, 30)), 'أمس');
    });
  });
}
