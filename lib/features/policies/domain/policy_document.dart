import 'dart:convert';

/// A policy page as exported by the web store at `/policies/<slug>.json` (Arabic only here).
sealed class PolicyBlock {
  const PolicyBlock();
}

final class PolicyParagraph extends PolicyBlock {
  final String text;
  const PolicyParagraph(this.text);
}

final class PolicyList extends PolicyBlock {
  final List<String> items;
  const PolicyList(this.items);
}

/// Shop contact details (phone, WhatsApp, address, hours) filled from the shop profile.
final class PolicyContact extends PolicyBlock {
  const PolicyContact();
}

class PolicySection {
  final String heading;
  final List<PolicyBlock> blocks;
  const PolicySection(this.heading, this.blocks);
}

class PolicyDocument {
  final String slug;
  final String title;
  final String intro;
  final String version;
  final List<PolicySection> sections;
  const PolicyDocument({
    required this.slug,
    required this.title,
    required this.intro,
    required this.version,
    required this.sections,
  });

  /// Throws [FormatException] when [raw] is not a policy export.
  factory PolicyDocument.parse(String raw) {
    final j = jsonDecode(raw);
    if (j is! Map || j['sections'] is! List || j['title'] is! Map) {
      throw const FormatException('not a policy document');
    }
    String ar(Object? v) =>
        v is Map && v['ar'] is String ? v['ar'] as String : '';
    final sections = <PolicySection>[];
    for (final s in (j['sections'] as List)) {
      if (s is! Map) continue;
      final blocks = <PolicyBlock>[];
      for (final b in (s['blocks'] is List ? s['blocks'] as List : const [])) {
        if (b is! Map) continue;
        switch (b['type']) {
          case 'p':
            final t = ar(b['text']);
            if (t.isNotEmpty) blocks.add(PolicyParagraph(t));
          case 'list':
            final items = [
              for (final i
                  in (b['items'] is List ? b['items'] as List : const []))
                if (ar(i).isNotEmpty) ar(i)
            ];
            if (items.isNotEmpty) blocks.add(PolicyList(items));
          case 'contact':
            blocks.add(const PolicyContact());
        }
      }
      sections.add(PolicySection(ar(s['heading']), blocks));
    }
    return PolicyDocument(
      slug: j['slug'] is String ? j['slug'] as String : '',
      title: ar(j['title']),
      intro: ar(j['intro']),
      version: j['version'] is String ? j['version'] as String : '',
      sections: sections,
    );
  }

  /// Replaces `{{token}}` with [values]. A paragraph or list item that still has an unknown token
  /// is left out rather than shown half-empty.
  PolicyDocument resolve(Map<String, String> values) {
    final re = RegExp(r'\{\{([a-z_]+)\}\}');
    String? fill(String t) {
      var ok = true;
      final out = t.replaceAllMapped(re, (m) {
        final v = values[m[1]];
        if (v == null || v.trim().isEmpty) ok = false;
        return v ?? '';
      });
      return ok ? out : null;
    }

    final out = <PolicySection>[];
    for (final s in sections) {
      final blocks = <PolicyBlock>[];
      for (final b in s.blocks) {
        switch (b) {
          case PolicyParagraph():
            final t = fill(b.text);
            if (t != null) blocks.add(PolicyParagraph(t));
          case PolicyList():
            final items = <String>[];
            for (final i in b.items) {
              final t = fill(i);
              if (t != null) items.add(t);
            }
            if (items.isNotEmpty) blocks.add(PolicyList(items));
          case PolicyContact():
            blocks.add(b);
        }
      }
      out.add(PolicySection(s.heading, blocks));
    }
    return PolicyDocument(
      slug: slug,
      title: title,
      intro: fill(intro) ?? '',
      version: version,
      sections: out,
    );
  }
}

/// Slugs the web exports at `/policies/<slug>.json`.
const policySlugs = {
  'privacy',
  'terms',
  'returns',
  'delivery',
  'contact',
  'delete-account',
};

/// `/terms`, `/privacy-policy` or a full link on [origin] -> export slug; null for anything else
/// (the caller then opens the link in the browser).
String? policySlugFor(String raw, {required String origin}) {
  final u = raw.trim();
  Uri? uri;
  if (u.startsWith('/') && !u.startsWith('//')) {
    uri = Uri.tryParse(u);
  } else if (u.startsWith('https://')) {
    final parsed = Uri.tryParse(u);
    final o = Uri.tryParse(origin);
    if (parsed != null && o != null && parsed.host == o.host) uri = parsed;
  }
  if (uri == null || uri.pathSegments.isEmpty) return null;
  var slug = uri.pathSegments.where((s) => s.isNotEmpty).last;
  if (slug == 'privacy-policy') slug = 'privacy';
  return policySlugs.contains(slug) ? slug : null;
}
