import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/spacing.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/plural.dart';
import '../../../core/strings.dart';
import '../../../core/widgets/stale_note.dart';
import '../../../data/models/product.dart';
import '../../../ui/app_scaffold.dart';
import '../../../ui/app_sheet.dart';
import '../../../ui/app_top_bar.dart';
import '../../../ui/buttons.dart';
import '../../../ui/cart_action.dart';
import '../../../ui/form_kit.dart';
import '../../../ui/gradients.dart';
import '../../../ui/icons.dart';
import '../../../ui/product_card.dart';
import '../../../ui/skeleton.dart';
import '../../../ui/states.dart';
import '../../promotions/promo_inline.dart';
import '../../search/presentation/no_results.dart';
import '../../search/presentation/search_controllers.dart';
import '../../search/presentation/search_panel.dart';
import '../domain/catalog_query.dart';
import 'catalog_controller.dart';
import 'filter_sheet.dart';

const _types = <(String?, String)>[
  (null, Ar.filterAll),
  ('laptop', Ar.filterLaptops),
  ('phone', Ar.filterPhones),
  ('accessory', Ar.filterAccessories),
];

const _sorts = <(String, String)>[
  ('newest', 'الأحدث'),
  ('price_asc', 'السعر: من الأقل إلى الأعلى'),
  ('price_desc', 'السعر: من الأعلى إلى الأقل'),
  ('featured', Ar.sortFeatured),
];

class CatalogScreen extends ConsumerStatefulWidget {
  final String? initialType;
  final String? initialSearch;
  final bool autofocusSearch;
  const CatalogScreen(
      {super.key,
      this.initialType,
      this.initialSearch,
      this.autofocusSearch = false});
  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends ConsumerState<CatalogScreen> {
  late final CatalogQuery _initial = CatalogQuery(
      type: widget.initialType, search: (widget.initialSearch ?? '').trim());
  final _scroll = ScrollController();
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _searchCtrl.text = widget.initialSearch ?? '';
    _searchFocus.addListener(() => setState(() {}));
    _scroll.addListener(() {
      if (_scroll.hasClients &&
          _scroll.position.pixels > _scroll.position.maxScrollExtent - 600) {
        unawaited(
            ref.read(catalogControllerProvider(_initial).notifier).loadMore());
      }
    });
  }

  @override
  void didUpdateWidget(covariant CatalogScreen old) {
    super.didUpdateWidget(old);
    // The router reuses this screen for /catalog?type=... links (home categories).
    if (old.initialType != widget.initialType) {
      _ctrl.setType(widget.initialType);
    }
    if (old.initialSearch != widget.initialSearch) {
      _searchCtrl.text = widget.initialSearch ?? '';
      _ctrl.setSearch(widget.initialSearch ?? '');
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  CatalogController get _ctrl =>
      ref.read(catalogControllerProvider(_initial).notifier);

  void _runSearch(String term) {
    final t = term.trim();
    _searchCtrl.text = t;
    _searchFocus.unfocus();
    ref.read(suggestionsControllerProvider.notifier).reset();
    if (t.length >= 2) {
      unawaited(ref.read(recentSearchesProvider.notifier).add(t));
    }
    _ctrl.setSearch(t);
  }

  void _openProduct(String slug) {
    _searchFocus.unfocus();
    context.push('/products/$slug');
  }

  void _pickBrand(String slug) {
    _searchFocus.unfocus();
    _searchCtrl.clear();
    ref.read(suggestionsControllerProvider.notifier).reset();
    final q = ref.read(catalogControllerProvider(_initial)).query;
    _ctrl.resetTo(CatalogQuery(type: q.type, sort: q.sort, brand: slug));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(catalogControllerProvider(_initial));
    final q = state.query;
    final searching = _searchFocus.hasFocus;

    return AppScaffold(
      appBar: const AppTopBar(
          title: Ar.catalogTitle, showBack: false, actions: [CartAction()]),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: TextField(
              controller: _searchCtrl,
              focusNode: _searchFocus,
              autofocus: widget.autofocusSearch,
              textInputAction: TextInputAction.search,
              keyboardType: TextInputType.text,
              scrollPadding: fieldScrollPadding(context),
              onSubmitted: _runSearch,
              onChanged: (v) {
                ref.read(suggestionsControllerProvider.notifier).onChanged(v);
                setState(() {});
              },
              decoration: InputDecoration(
                hintText: Ar.searchHint,
                prefixIcon: Icon(LucideIcons.search,
                    size: 20, color: context.wex.muted),
                suffixIcon: (searching || _searchCtrl.text.isNotEmpty)
                    ? IconButton(
                        tooltip: _searchCtrl.text.isNotEmpty
                            ? Ar.searchClearText
                            : Ar.searchClose,
                        icon: const Icon(LucideIcons.x, size: 20),
                        onPressed: () {
                          if (_searchCtrl.text.isNotEmpty) {
                            _searchCtrl.clear();
                            ref
                                .read(suggestionsControllerProvider.notifier)
                                .reset();
                            if (q.search.isNotEmpty) _ctrl.setSearch('');
                            setState(() {});
                          } else {
                            _searchFocus.unfocus();
                          }
                        },
                      )
                    : null,
              ),
            ),
          ),
        ),
        if (searching)
          Expanded(
            child: SearchPanel(
              text: _searchCtrl.text,
              onSearch: _runSearch,
              onProduct: _openProduct,
              onBrand: _pickBrand,
            ),
          )
        else ...[
          const StaleNote(),
          SizedBox(
            height: 44,
            child: EdgeFade(
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _types.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final t = _types[i];
                  final selected = q.type == t.$1;
                  return ChoiceChip(
                    label: Text(t.$2),
                    selected: selected,
                    labelStyle: WexText.body.copyWith(
                        color:
                            selected ? context.wex.onInverse : context.wex.text,
                        fontWeight: FontWeight.w500),
                    onSelected: (_) => _ctrl.setType(t.$1),
                  );
                },
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text(state.loading ? ' ' : resultsLabel(state.total),
                      style: context.wex.bodyS),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    TextButton.icon(
                      onPressed: () => _openSort(q.sort),
                      icon: const Icon(LucideIcons.arrowUpDown, size: 18),
                      label: const Text('ترتيب'),
                    ),
                    TextButton.icon(
                      onPressed: () => _openFilters(q),
                      icon: const Icon(LucideIcons.slidersHorizontal, size: 18),
                      label: Text(q.activeCount == 0
                          ? Ar.filterButton
                          : Ar.filterButtonCount(q.activeCount)),
                    ),
                  ]),
                ]),
          ),
          if (q.activeCount > 0)
            _ActiveFilters(
                query: q,
                onRemove: _ctrl.removeFilter,
                onClear: _ctrl.clearFilters),
          const Divider(),
          Expanded(child: _results(state)),
        ],
      ]),
    );
  }

  Widget _results(CatalogState state) {
    final ctrl = _ctrl;
    if (state.loading) {
      return SkeletonScope(
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: AppScaffold.listPadding(context, top: 12),
          children: [for (var i = 0; i < 3; i++) const _SkeletonRow()],
        ),
      );
    }
    if (state.error != null && state.items.isEmpty) {
      return ErrorState(
          message: Ar.productsLoadError,
          error: state.error,
          onRetry: ctrl.refresh);
    }
    if (state.items.isEmpty) {
      return NoResults(
        search: state.query.search,
        hasFilters: state.query.activeCount > 0,
        onClearFilters: ctrl.clearFilters,
        onCategory: (type) {
          _searchCtrl.clear();
          ctrl.resetTo(CatalogQuery(type: type));
        },
      );
    }
    final rows = productRows(
      state.items,
      (p) => ProductCard(
          product: p, onTap: () => context.push('/products/${p.slug}')),
    );
    // A promo card spans both columns after every 3rd row (every 6th slot).
    final children = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      children.add(rows[i]);
      if ((i + 1) % 3 == 0) {
        children.add(const PromoInline(placement: 'store_inline'));
      }
    }
    return RefreshIndicator(
      color: context.wex.primary,
      onRefresh: ctrl.refresh,
      child: ListView(
        controller: _scroll,
        padding: AppScaffold.listPadding(context, top: 12),
        children: [
          ...children,
          if (state.loadingMore) const SkeletonScope(child: _SkeletonRow()),
          if (state.moreError != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(children: [
                Text(Ar.loadMoreError, style: context.wex.bodyS),
                const SizedBox(height: 8),
                SecondaryButton(Ar.retry,
                    expand: false, onPressed: () => unawaited(ctrl.loadMore())),
              ]),
            ),
        ],
      ),
    );
  }

  void _openSort(String current) {
    showAppSheet<void>(
      context,
      title: 'ترتيب النتائج',
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          for (final s in _sorts)
            ListTile(
              title: Text(s.$2, style: WexText.body),
              trailing: s.$1 == current
                  ? Icon(LucideIcons.check,
                      size: 20, color: context.wex.primary)
                  : null,
              onTap: () {
                Navigator.of(ctx).pop();
                _ctrl.setSort(s.$1);
              },
            ),
        ],
      ),
    );
  }

  void _openFilters(CatalogQuery q) {
    showAppSheet<void>(
      context,
      title: Ar.filterTitle,
      builder: (ctx) => FilterSheet(
          query: q,
          onApply: (draft) {
            Navigator.of(ctx).pop();
            _ctrl.applyFilters(draft);
          }),
    );
  }
}

/// One removable chip per active filter, plus "clear all".
class _ActiveFilters extends ConsumerWidget {
  final CatalogQuery query;
  final ValueChanged<String> onRemove;
  final VoidCallback onClear;
  const _ActiveFilters(
      {required this.query, required this.onRemove, required this.onClear});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Facet labels are only needed to name spec chips: no request without spec filters.
    final facets = query.spec.isEmpty
        ? null
        : ref.watch(facetsProvider(query)).valueOrNull;
    final brands = ref.watch(brandsProvider).valueOrNull ?? const [];
    String label(ActiveFilter f) {
      switch (f.kind) {
        case 'brand':
          for (final b in brands) {
            if (b.slug == f.value) return b.name;
          }
          return f.value ?? '';
        case 'condition':
          return conditionLabel(f.value ?? '');
        case 'price':
          return Ar.priceRangeLabel(
              query.minPriceSdg?.toString(), query.maxPriceSdg?.toString());
        case 'stock':
          return Ar.filterInStock;
        default:
          final field = facets?.field(f.specKey ?? '');
          if (f.value == null) return field?.label ?? f.specKey ?? '';
          return field?.optionLabel(f.value!) ?? f.value!;
      }
    }

    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        children: [
          for (final f in query.activeFilters)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: InputChip(
                label: Text(label(f)),
                onDeleted: () => onRemove(f.id),
                deleteButtonTooltipMessage: Ar.activeFilterRemove(label(f)),
                labelStyle: WexText.bodyS.copyWith(color: context.wex.text),
              ),
            ),
          TextButton(
              onPressed: onClear, child: const Text(Ar.activeFilterClearAll)),
        ],
      ),
    );
  }
}

class _SkeletonRow extends StatelessWidget {
  const _SkeletonRow();
  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: Row(children: [
          Expanded(child: _SkeletonCard()),
          SizedBox(width: 12),
          Expanded(child: _SkeletonCard()),
        ]),
      );
}

class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard();
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: context.wex.surface,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: context.wex.line),
        ),
        child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                  aspectRatio: 4 / 3,
                  child: SkeletonBox(height: double.infinity)),
              SizedBox(height: 12),
              SkeletonBox(height: 12, width: 60),
              SizedBox(height: 8),
              SkeletonBox(height: 16, width: 120),
              SizedBox(height: 16),
              SkeletonBox(height: 18, width: 90),
              SizedBox(height: 12),
              SkeletonBox(height: 40, width: 40),
            ]),
      );
}
