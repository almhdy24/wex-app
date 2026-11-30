import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/spacing.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/money.dart';
import '../../../core/strings.dart';
import '../../../ui/app_scaffold.dart';
import '../../../ui/app_top_bar.dart';
import '../../../ui/icons.dart';
import '../../../ui/money_text.dart';
import '../../../ui/product_image.dart';
import '../../../ui/skeleton.dart';
import '../../../ui/states.dart';
import '../domain/compare_table.dart';
import 'compare_controller.dart';

class CompareScreen extends ConsumerStatefulWidget {
  const CompareScreen({super.key});
  @override
  ConsumerState<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends ConsumerState<CompareScreen> {
  bool _onlyDiff = false;

  @override
  Widget build(BuildContext context) {
    final picked = ref.watch(compareControllerProvider);
    const bar = AppTopBar(title: Ar.compareTitle);
    if (picked.length < 2) {
      return AppScaffold(
        appBar: bar,
        body: EmptyState(
          icon: LucideIcons.scale,
          title: Ar.compareNeedTwo,
          actionLabel: Ar.browseStore,
          onAction: () => context.go('/catalog'),
        ),
      );
    }
    final key = [for (final p in picked) p.id].join(',');
    final table = ref.watch(compareTableProvider(key));
    return AppScaffold(
      appBar: bar,
      body: table.when(
        loading: () => SkeletonScope(
            child: ListView(
                padding: AppScaffold.listPadding(context),
                children: const [
              SkeletonBox(height: 160, radius: Radii.card),
              SizedBox(height: 12),
              SkeletonBox(height: 220, radius: Radii.card),
            ])),
        error: (e, _) => ErrorState(
            error: e,
            message: Ar.compareLoadError,
            onRetry: () => ref.invalidate(compareTableProvider(key))),
        data: (t) => _Body(
          table: t,
          onlyDiff: _onlyDiff,
          onToggleDiff: (v) => setState(() => _onlyDiff = v),
        ),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  final CompareTable table;
  final bool onlyDiff;
  final ValueChanged<bool> onToggleDiff;
  const _Body(
      {required this.table,
      required this.onlyDiff,
      required this.onToggleDiff});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = onlyDiff ? table.differingRows : table.rows;
    final cheapest = table.cheapestIndex;
    return ListView(
      padding: AppScaffold.listPadding(context, top: 4),
      children: [
        _Header(table: table, cheapest: cheapest),
        const SizedBox(height: 8),
        MergeSemantics(
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(Ar.compareOnlyDiff, style: WexText.body),
            value: onlyDiff,
            onChanged: onToggleDiff,
          ),
        ),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(Ar.compareNoDiff,
                textAlign: TextAlign.center, style: context.wex.bodyS),
          ),
        for (final r in rows) _Row(row: r, table: table),
      ],
    );
  }
}

class _Header extends ConsumerWidget {
  final CompareTable table;
  final int? cheapest;
  const _Header({required this.table, required this.cheapest});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < table.products.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: _ProductHead(
                product: table.products[i],
                cheapest: cheapest == i,
                onRemove: () => ref
                    .read(compareControllerProvider.notifier)
                    .remove(table.products[i].item.id),
              ),
            ),
          ],
        ],
      );
}

class _ProductHead extends StatelessWidget {
  final CompareProduct product;
  final bool cheapest;
  final VoidCallback onRemove;
  const _ProductHead(
      {required this.product, required this.cheapest, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final p = product.item;
    final name = p.title.full;
    return Semantics(
      container: true,
      label:
          '$name، ${formatMoney(p.priceSdg)}${cheapest ? '، ${Ar.compareCheapest}' : ''}',
      excludeSemantics: true,
      child: Material(
        color: context.wex.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.card),
            side: BorderSide(
                color: cheapest ? context.wex.primary : context.wex.line)),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.card),
          onTap: () => context.push('/products/${p.slug}'),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Stack(children: [
                    ProductPhoto(
                        url: p.cardUrl,
                        padding: 0,
                        memWidth: 300,
                        fit: BoxFit.cover,
                        radius: BorderRadius.circular(Radii.tag)),
                    PositionedDirectional(
                      top: 0,
                      end: 0,
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: IconButton(
                          tooltip: Ar.compareRemoveItem(name),
                          icon: Icon(LucideIcons.circleX,
                              size: 20, color: context.wex.text),
                          onPressed: onRemove,
                        ),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  Text(name,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: WexText.bodyS.copyWith(
                          color: context.wex.text,
                          fontWeight: FontWeight.w600)),
                  MoneyText(p.priceSdg, style: WexText.priceM),
                  if (cheapest)
                    Text(Ar.compareCheapest,
                        style: context.wex.label
                            .copyWith(color: context.wex.primary)),
                ]),
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final CompareRow row;
  final CompareTable table;
  const _Row({required this.row, required this.table});

  @override
  Widget build(BuildContext context) {
    final unit = (row.unit ?? '').isEmpty ? '' : ' ${row.unit}';
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Flexible(child: Text(row.label, style: context.wex.label)),
          if (row.different) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                  color: context.wex.accentSoft,
                  borderRadius: BorderRadius.circular(Radii.tag)),
              child: Text(Ar.compareDifferent,
                  style:
                      context.wex.label.copyWith(color: context.wex.accentInk)),
            ),
          ],
        ]),
        const SizedBox(height: 4),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < table.products.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  container: true,
                  label:
                      '${table.products[i].item.title.full}، ${row.label}، ${cellText(row.values[i])}$unit${row.different ? '، ${Ar.compareDifferent}' : ''}',
                  excludeSemantics: true,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: row.different
                          ? context.wex.accentSoft
                          : context.wex.surface,
                      borderRadius: BorderRadius.circular(Radii.control),
                      border: Border.all(
                          color: row.different
                              ? context.wex.accentLine
                              : context.wex.line),
                    ),
                    child: Text('${cellText(row.values[i])}$unit',
                        style: WexText.bodyS.copyWith(
                            color: context.wex.text,
                            fontWeight: row.different
                                ? FontWeight.w600
                                : FontWeight.w400)),
                  ),
                ),
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}
