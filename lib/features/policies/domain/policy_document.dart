import 'dart:convert';

/// A stored page as the API serves it: `GET /pages/{slug}?lang=ar|en`. The text is written in the
/// admin; nothing of it lives in the app.
class PolicyDocument {
  final String slug;
  final String title;
  final String body;
  final String effectiveDate;
  final String updatedAt;
  final String etag;

  /// Language actually served (an English request may come back as 'ar').
  final String lang;
  const PolicyDocument({
    required this.slug,
    required this.title,
    required this.body,
    this.effectiveDate = '',
    this.updatedAt = '',
    this.etag = '',
    this.lang = 'ar',
  });

  /// Throws [FormatException] when [data] is not a page.
  factory PolicyDocument.fromJson(Object? data) {
    if (data is! Map || data['body'] is! String || data['title'] is! String) {
      throw const FormatException('not a page');
    }
    String s(String k) => data[k] is String ? data[k] as String : '';
    return PolicyDocument(
      slug: s('slug'),
      title: s('title'),
      body: s('body'),
      effectiveDate: s('effective_date'),
      updatedAt: s('updated_at'),
      etag: s('etag'),
      lang: s('lang') == 'en' ? 'en' : 'ar',
    );
  }

  factory PolicyDocument.decode(String raw) =>
      PolicyDocument.fromJson(jsonDecode(raw));

  String encode() => jsonEncode({
        'slug': slug,
        'title': title,
        'body': body,
        'effective_date': effectiveDate,
        'updated_at': updatedAt,
        'etag': etag,
        'lang': lang,
      });

  List<PolicyBlock> get blocks => parsePolicyBody(body);
}

sealed class PolicyBlock {
  const PolicyBlock();
}

/// `## text`
final class PolicyHeading extends PolicyBlock {
  final String text;
  const PolicyHeading(this.text);
}

/// `### text` (an FAQ question)
final class PolicySubheading extends PolicyBlock {
  final String text;
  const PolicySubheading(this.text);
}

/// Consecutive plain lines; a single newline is a line break.
final class PolicyParagraph extends PolicyBlock {
  final List<String> lines;
  const PolicyParagraph(this.lines);
  String get text => lines.join('\n');
}

/// Consecutive `- ` lines.
final class PolicyList extends PolicyBlock {
  final List<String> items;
  const PolicyList(this.items);
}

/// A line that is exactly `{{delete_account_form}}`.
final class PolicyDeleteForm extends PolicyBlock {
  const PolicyDeleteForm();
}

const deleteFormToken = '{{delete_account_form}}';

/// Body format: `## ` heading, `### ` sub-heading, `- ` list item, blank line = new paragraph,
/// single newline = line break, [deleteFormToken] alone on a line = the deletion entry.
List<PolicyBlock> parsePolicyBody(String body) {
  final out = <PolicyBlock>[];
  var para = <String>[];
  var items = <String>[];
  void flush() {
    if (para.isNotEmpty) out.add(PolicyParagraph(para));
    if (items.isNotEmpty) out.add(PolicyList(items));
    para = [];
    items = [];
  }

  for (final raw in body.replaceAll('\r\n', '\n').split('\n')) {
    final line = raw.trimRight();
    final t = line.trim();
    if (t.isEmpty) {
      flush();
    } else if (t == deleteFormToken) {
      flush();
      out.add(const PolicyDeleteForm());
    } else if (t.startsWith('### ')) {
      flush();
      out.add(PolicySubheading(t.substring(4).trim()));
    } else if (t.startsWith('## ')) {
      flush();
      out.add(PolicyHeading(t.substring(3).trim()));
    } else if (t.startsWith('- ')) {
      if (para.isNotEmpty) {
        out.add(PolicyParagraph(para));
        para = [];
      }
      items.add(t.substring(2).trim());
    } else {
      if (items.isNotEmpty) {
        out.add(PolicyList(items));
        items = [];
      }
      para.add(t);
    }
  }
  flush();
  return out;
}

/// The eight stored pages.
const policySlugs = {
  'privacy',
  'terms',
  'returns',
  'delivery',
  'contact',
  'faq',
  'delete-account',
  'about',
};

/// `/terms`, `/privacy-policy` or a full link on [origin] -> page slug; null for anything else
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
