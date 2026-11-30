/// Grade explainer text from GET /spec-schema `meta.condition_grades`. The app never invents what
/// a grade means: no text from the API, no explainer.
class ConditionGradeInfo {
  final String value; // new | A | B | C
  final String label;
  final String explain;
  const ConditionGradeInfo(this.value, this.label, this.explain);
}

class SpecField {
  final String key;
  final String label;
  final String type;
  final String group;
  const SpecField(this.key, this.label, this.type, this.group);
}

class ProductMeta {
  final List<ConditionGradeInfo> grades;
  final List<SpecField> fields;
  const ProductMeta({this.grades = const [], this.fields = const []});
  static const empty = ProductMeta();

  ConditionGradeInfo? grade(String? value) {
    if (value == null) return null;
    for (final g in grades) {
      if (g.value == value) return g;
    }
    return null;
  }
}

/// `data`: list of schemas each with `fields`; `meta`: `{condition_grades:[{value,label,explain}]}`.
ProductMeta parseProductMeta(Object? data, Object? meta) {
  final grades = <ConditionGradeInfo>[];
  final rawGrades = meta is Map ? meta['condition_grades'] : null;
  if (rawGrades is List) {
    for (final g in rawGrades) {
      if (g is! Map) continue;
      final explain = (g['explain'] ?? '').toString().trim();
      final label = (g['label'] ?? '').toString().trim();
      if (label.isNotEmpty && explain.isNotEmpty) {
        grades.add(
            ConditionGradeInfo((g['value'] ?? '').toString(), label, explain));
      }
    }
  }
  final fields = <SpecField>[];
  final seen = <String>{};
  if (data is List) {
    for (final schema in data) {
      final list = schema is Map ? schema['fields'] : null;
      if (list is! List) continue;
      for (final f in list) {
        if (f is! Map) continue;
        final label = (f['label'] ?? '').toString();
        if (label.isEmpty || !seen.add(label)) continue;
        fields.add(SpecField((f['key'] ?? '').toString(), label,
            (f['type'] ?? '').toString(), (f['group'] ?? 'extra').toString()));
      }
    }
  }
  return ProductMeta(grades: grades, fields: fields);
}

const specGroupOrder = ['basic', 'cpu', 'memory', 'gpu', 'screen', 'extra'];

/// Group titles (same wording as the web store).
const specGroupTitles = {
  'basic': 'الأساسيات',
  'cpu': 'المعالج',
  'memory': 'الذاكرة والتخزين',
  'gpu': 'الرسوميات',
  'screen': 'الشاشة',
  'extra': 'تفاصيل أخرى',
};

/// Labels the API composes from several fields take the group of their first field.
const _compositeGroup = {
  'المعالج': 'cpu',
  'الرام': 'memory',
  'التخزين': 'memory',
  'بطاقة الرسوميات': 'gpu',
  'الشاشة': 'screen',
};

class SpecItem {
  final String label;
  final String value;

  /// Individual values of a multi-select row (2 or more), else null.
  final List<String>? chips;
  const SpecItem(this.label, this.value, this.chips);
}

class SpecGroup {
  final String group;
  final String title;
  final List<SpecItem> rows;
  const SpecGroup(this.group, this.title, this.rows);
}

/// Groups `{label: text}` by the schema groups (matched by label). Empty values are dropped.
List<SpecGroup> groupSpecs(Map<String, String> specs, List<SpecField> fields) {
  final byLabel = {for (final f in fields) f.label: f};
  final buckets = <String, List<SpecItem>>{};
  specs.forEach((label, raw) {
    final value = raw.trim();
    if (value.isEmpty) return;
    final field = byLabel[label];
    final group = field?.group ?? _compositeGroup[label] ?? 'extra';
    final chips = field?.type == 'multiselect'
        ? value
            .split(RegExp(r'\s*،\s*'))
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : null;
    (buckets[group] ??= []).add(SpecItem(
        label, value, chips != null && chips.length > 1 ? chips : null));
  });
  final known = specGroupOrder.where(buckets.containsKey);
  final unknown = buckets.keys.where((g) => !specGroupOrder.contains(g));
  return [
    for (final g in [...known, ...unknown])
      SpecGroup(g, specGroupTitles[g] ?? specGroupTitles['extra']!, buckets[g]!)
  ];
}
