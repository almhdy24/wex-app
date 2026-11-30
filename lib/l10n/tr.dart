import 'strings.g.dart';

/// Shared copy lookup (docs/copy/strings.ar.json, generated into [kStrings]).
/// `tr('home.sections.latest')`; placeholders: `tr('notify.paid', {'orderNo': no})`.
/// A missing key asserts in debug and returns the key itself in release (never throws).
String tr(String key, [Map<String, Object?> params = const {}]) {
  final text = kStrings[key];
  assert(text != null, 'missing shared string: $key');
  if (text == null) return key;
  if (params.isEmpty) return text;
  return text.replaceAllMapped(RegExp(r'\{([A-Za-z_]\w*)\}'),
      (m) => '${params[m.group(1)] ?? m.group(0)}');
}
