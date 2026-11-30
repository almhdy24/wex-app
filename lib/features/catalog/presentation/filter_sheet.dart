import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/typography.dart';
import '../../../core/strings.dart';
import '../../../core/utils/ascii_digits.dart';
import '../../../data/models/catalog_meta.dart';
import '../../../ui/buttons.dart';
import '../../../ui/form_kit.dart';
import '../domain/catalog_query.dart';
import '../domain/facets.dart';
import 'catalog_controller.dart';

const _conditions = <(String?, String)>[
  (null, Ar.filterAll),
  ('new', Ar.condNew),
  ('used_imported', Ar.condUsed),
  ('refurbished', Ar.condRefurb),
];

String _num(num v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toString();

String bucketLabel(FacetBucket b, String? unit) {
  final u = (unit ?? '').isEmpty ? '' : ' $unit';
  return b.min == b.max
      ? '${_num(b.min)}$u'
      : '${_num(b.min)} - ${_num(b.max)}$u';
}

/// Filter sheet content: condition, stock, brand, price and the spec facets of the current
/// selection (with counts). Edits stay in a draft until "عرض النتائج"; counts are for the query
/// that is on screen, so changing chips does not trigger a request per tap.
class FilterSheet extends ConsumerStatefulWidget {
  final CatalogQuery query;
  final ValueChanged<CatalogQuery> onApply;
  const FilterSheet({super.key, required this.query, required this.onApply});
  @override
  ConsumerState<FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<FilterSheet> {
  late CatalogQuery _draft = widget.query;
  late final _min =
      TextEditingController(text: widget.query.minPriceSdg?.toString() ?? '');
  late final _max =
      TextEditingController(text: widget.query.maxPriceSdg?.toString() ?? '');

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  int? _parse(TextEditingController c) {
    final digits = toAsciiDigits(c.text).replaceAll(RegExp(r'[^0-9]'), '');
    return digits.isEmpty ? null : int.tryParse(digits);
  }

  CatalogQuery _withPrice() {
    final lo = _parse(_min), hi = _parse(_max);
    final d = _draft.copyWith(clearPrice: true);
    return (lo == null && hi == null)
        ? d
        : d.copyWith(minPriceSdg: lo, maxPriceSdg: hi);
  }

  void _apply() => widget.onApply(_withPrice());

  void _toggleValue(String key, String value) {
    final cur = _draft.spec[key];
    final vals = {...?cur?.values};
    if (!vals.remove(value)) vals.add(value);
    final next = {..._draft.spec};
    if (vals.isEmpty) {
      next.remove(key);
    } else {
      next[key] = SpecSelection(values: vals);
    }
    setState(() => _draft = _draft.copyWith(spec: next));
  }

  void _toggleBucket(String key, FacetBucket b) {
    final cur = _draft.spec[key];
    final same = cur != null && cur.min == b.min && cur.max == b.max;
    final next = {..._draft.spec};
    if (same) {
      next.remove(key);
    } else {
      next[key] = SpecSelection(min: b.min, max: b.max);
    }
    setState(() => _draft = _draft.copyWith(spec: next));
  }

  Widget _title(String t) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 8),
        child: Text(t, style: WexText.titleM),
      );

  Widget _chip(String label, bool selected, VoidCallback onTap,
          {bool ltr = false}) =>
      FilterChip(
        label: Text(label, textDirection: ltr ? TextDirection.ltr : null),
        selected: selected,
        showCheckmark: false,
        labelStyle: WexText.body.copyWith(
            color: selected ? context.wex.onInverse : context.wex.text),
        onSelected: (_) => onTap(),
      );

  @override
  Widget build(BuildContext context) {
    final brands = ref.watch(brandsProvider).valueOrNull ?? const <Brand>[];
    final facets = ref.watch(facetsProvider(widget.query));
    return Padding(
      // The keyboard shrinks the sheet; the footer stays above it.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Flexible(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _title(Ar.filterCondition),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final c in _conditions)
                  _chip(c.$2, _draft.condition == c.$1, () {
                    setState(() => _draft = c.$1 == null
                        ? _draft.copyWith(clearCondition: true)
                        : _draft.copyWith(condition: c.$1));
                  }),
              ]),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                _chip(
                    Ar.filterInStock,
                    _draft.inStock,
                    () => setState(() =>
                        _draft = _draft.copyWith(inStock: !_draft.inStock))),
              ]),
              if (brands.isNotEmpty) ...[
                _title(Ar.filterBrand),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  _chip(Ar.filterAll, _draft.brand == null, () {
                    setState(() => _draft = _draft.copyWith(clearBrand: true));
                  }),
                  for (final b in brands)
                    _chip(b.name, _draft.brand == b.slug, () {
                      setState(() => _draft = _draft.copyWith(brand: b.slug));
                    }, ltr: true),
                ]),
              ],
              _title(Ar.filterPrice),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _min,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.next,
                    scrollPadding: fieldScrollPadding(context),
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(hintText: Ar.filterFrom),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _max,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    scrollPadding: fieldScrollPadding(context),
                    onSubmitted: (_) => _apply(),
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(hintText: Ar.filterTo),
                  ),
                ),
              ]),
              ...facets.when(
                loading: () => [
                  const SizedBox(height: 16),
                  Semantics(
                      label: Ar.filterFacetsLoading,
                      child: const LinearProgressIndicator(minHeight: 2)),
                ],
                error: (_, __) => [
                  const SizedBox(height: 16),
                  Text(Ar.filterFacetsError, style: context.wex.bodyS),
                ],
                data: (f) => [for (final field in f.fields) ..._facet(field)],
              ),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(children: [
            Expanded(
                child: SecondaryButton(Ar.filterClearAll, onPressed: () {
              _min.clear();
              _max.clear();
              setState(() => _draft = _draft.clearFilters());
            })),
            const SizedBox(width: 12),
            Expanded(
                flex: 2,
                child: PrimaryButton(Ar.filterShow, onPressed: _apply)),
          ]),
        ),
      ]),
    );
  }

  List<Widget> _facet(FacetField f) {
    final sel = _draft.spec[f.key];
    final title = (f.unit ?? '').isEmpty ? f.label : '${f.label} (${f.unit})';
    return [
      _title(title),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (f.isRange)
          for (final b in f.buckets)
            _chip(
                Ar.facetOption(bucketLabel(b, f.unit), b.count),
                sel != null && sel.min == b.min && sel.max == b.max,
                () => _toggleBucket(f.key, b))
        else
          for (final o in f.options)
            _chip(
                Ar.facetOption(o.label, o.count),
                sel?.values.contains(o.value) ?? false,
                () => _toggleValue(f.key, o.value)),
      ]),
    ];
  }
}
