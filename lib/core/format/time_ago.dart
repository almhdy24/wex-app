/// Arabic "time ago" labels (pure Dart). Plurals: 1 / 2 / 3–10 / 11+.
String _unit(int n, String one, String two, String few, String many) {
  if (n == 1) return one;
  if (n == 2) return two;
  if (n <= 10) return '$n $few';
  return '$n $many';
}

/// "الآن" / "منذ دقيقة" / "منذ دقيقتين" / "منذ 5 دقائق" / "منذ 11 دقيقة" / "منذ ساعة" ... / "منذ 3 أيام".
String timeAgo(DateTime nowUtc, DateTime thenUtc) {
  final s = nowUtc.difference(thenUtc).inSeconds;
  if (s < 45) return 'الآن';
  final m = (s / 60).round();
  if (m < 60) return 'منذ ${_unit(m, 'دقيقة', 'دقيقتين', 'دقائق', 'دقيقة')}';
  final h = (s / 3600).round();
  if (h < 24) return 'منذ ${_unit(h, 'ساعة', 'ساعتين', 'ساعات', 'ساعة')}';
  final d = (s / 86400).round();
  if (d < 30) return 'منذ ${_unit(d, 'يوم', 'يومين', 'أيام', 'يومًا')}';
  final mo = (d / 30).round();
  if (mo < 12) return 'منذ ${_unit(mo, 'شهر', 'شهرين', 'أشهر', 'شهرًا')}';
  final y = (d / 365).round().clamp(1, 99);
  return 'منذ ${_unit(y, 'سنة', 'سنتين', 'سنوات', 'سنة')}';
}

/// Notification center sections: اليوم / أمس / أقدم (Africa/Khartoum days).
String dayBucket(DateTime nowUtc, DateTime thenUtc) {
  DateTime day(DateTime u) {
    final k = u.toUtc().add(const Duration(hours: 2));
    return DateTime.utc(k.year, k.month, k.day);
  }

  final diff = day(nowUtc).difference(day(thenUtc)).inDays;
  if (diff <= 0) return 'اليوم';
  if (diff == 1) return 'أمس';
  return 'أقدم';
}
