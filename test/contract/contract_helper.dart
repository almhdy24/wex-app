import 'dart:convert';
import 'dart:io';

/// CONTRACT_DIR overrides the sibling wex-api folder (used to prove the tests fail on a changed
/// schema, same switch as the web tests).
final String contractDir =
    Platform.environment['CONTRACT_DIR'] ?? '../wex-api/docs/contracts';
final bool haveContracts = Directory(contractDir).existsSync();
final String? contractSkip = haveContracts
    ? null
    : 'API contracts not found at $contractDir (sibling repo wex-api missing): contract tests skipped';

Map<String, dynamic> loadContract(String name) =>
    jsonDecode(File('$contractDir/$name.json').readAsStringSync())
        as Map<String, dynamic>;

String readSource(String path) => File(path).readAsStringSync();

/// Property names of [node] (a schema object).
List<String> schemaFields(Map<String, dynamic> node) =>
    ((node['properties'] as Map?)?.keys ?? const <Object?>[])
        .map((e) => '$e')
        .toList();

/// A value that satisfies the schema node (first enum value, const, first non-null type, ...).
Object? sampleFor(Map<String, dynamic> node, Map<String, dynamic> root) {
  if (node[r'$ref'] != null) {
    final path = (node[r'$ref'] as String).replaceFirst('#/', '').split('/');
    Object? cur = root;
    for (final p in path) {
      cur = (cur as Map)[p];
    }
    return sampleFor(cur as Map<String, dynamic>, root);
  }
  if (node.containsKey('const')) return node['const'];
  if (node['enum'] is List) return (node['enum'] as List).first;
  if (node['oneOf'] is List) {
    final alt = (node['oneOf'] as List)
        .cast<Map<String, dynamic>>()
        .firstWhere((n) => n['type'] != 'null');
    return sampleFor(alt, root);
  }
  final t = node['type'];
  final type = t is List ? t.firstWhere((x) => x != 'null') : t;
  switch (type) {
    case 'object':
      return {
        for (final e in ((node['properties'] as Map?) ?? const {}).entries)
          '${e.key}': sampleFor(e.value as Map<String, dynamic>, root)
      };
    case 'array':
      return [sampleFor(node['items'] as Map<String, dynamic>, root)];
    case 'integer':
      return (node['minimum'] as num?)?.toInt() == 0
          ? 1
          : ((node['minimum'] as num?)?.toInt() ?? 1);
    case 'boolean':
      return true;
    case 'null':
      return null;
    default:
      if (node['format'] == 'date-time') return '2026-01-02T03:04:05Z';
      if (node['pattern'] != null) return 'عميل من الخرطوم';
      return 'قيمة';
  }
}

/// Keys the source reads: `j['k']`, `data['k']`, `e['k']`, `s('k')`.
Set<String> readKeys(String src) => {
      for (final m in RegExp(r"\b\w+\[\s*'([a-z_]+)'\s*\]").allMatches(src))
        m.group(1)!,
      for (final m in RegExp(r"\bs\('([a-z_]+)'\)").allMatches(src))
        m.group(1)!,
    };

class ContractProblems {
  final List<String> unhandled;
  final List<String> notInSchema;
  final List<String> staleAllow;
  const ContractProblems(this.unhandled, this.notInSchema, this.staleAllow);
  bool get ok => unhandled.isEmpty && notInSchema.isEmpty && staleAllow.isEmpty;
  @override
  String toString() =>
      'unhandled schema fields: $unhandled; keys read but not in schema: '
      '$notInSchema; stale allowlist entries: $staleAllow';
}

/// - unhandled: a schema field the source never mentions (quoted) and that is not in [allowUnread]
/// - notInSchema: a key the source reads that is not a schema field and not in [allowNotInSchema]
/// - staleAllow: allowlist entries no longer needed (keeps the lists honest)
ContractProblems checkContract({
  required Iterable<String> fields,
  required String source,
  Map<String, String> allowUnread = const {},
  Map<String, String> allowNotInSchema = const {},
}) {
  final reads = readKeys(source);
  final unread =
      fields.where((f) => !source.contains("'$f'")).toList(growable: false);
  return ContractProblems(
    unread.where((f) => !allowUnread.containsKey(f)).toList(),
    reads
        .where((k) => !fields.contains(k) && !allowNotInSchema.containsKey(k))
        .toList(),
    [
      ...allowUnread.keys
          .where((f) => !unread.contains(f))
          .map((f) => 'allowUnread:$f'),
      ...allowNotInSchema.keys
          .where((k) => !reads.contains(k) || fields.contains(k))
          .map((k) => 'allowNotInSchema:$k'),
    ],
  );
}
