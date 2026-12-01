import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/spacing.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/money.dart';
import '../../../core/strings.dart';
import '../../../features/cart/cart_controller.dart';
import '../../../ui/app_scaffold.dart';
import '../../../ui/app_toast.dart';
import '../../../ui/app_top_bar.dart';
import '../../../ui/buttons.dart';
import '../../../ui/icons.dart';
import '../../../ui/money_text.dart';
import '../../../ui/product_image.dart';
import '../../../ui/skeleton.dart';
import '../../../ui/states.dart';
import '../domain/compare_table.dart';
import 'compare_controller.dart';

/// Width of the fixed label column and the narrowest product column.
const double _labelW = 92;
const double _minColW = 132;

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
          title: picked.isEmpty ? Ar.compareEmptyTitle : Ar.compareBarPickOne,
          actionLabel: Ar.compareEmptyCta,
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
        data: (t) => t.products.length < 2
            // The deleted ids were just dropped; the screen above switches to the hint.
            ? const SizedBox.shrink()
            : _Body(
                table: t,
                onlyDiff: _onlyDiff,
                onToggleDiff: (v) => setState(() => _onlyDiff = v),
              ),
      ),
    );
  }
}

class _Body extends StatefulWidget {
  final CompareTable table;
  final bool onlyDiff;
  final ValueChanged<bool> onToggleDiff;
  const _Body(
      {required this.table,
      required this.onlyDiff,
      required this.onToggleDiff});

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final table = widget.table;
    final all = [conditionRow(table.products), ...table.rows];
    final rows = widget.onlyDiff
        ? [
            for (final r in all)
              if (r.different) r
          ]
        : all;
    final n = table.products.length;
    return ListView(
      padding: AppScaffold.listPadding(context, top: 4, horizontal: 0),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: MergeSemantics(
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(Ar.compareDiffOnly, style: WexText.body),
              value: widget.onlyDiff,
              onChanged: widget.onToggleDiff,
            ),
          ),
        ),
        LayoutBuilder(builder: (context, box) {
          final colW = ((box.maxWidth - _labelW) / n).clamp(_minColW, 400.0);
          final width = _labelW + colW * n;
          return SingleChildScrollView(
            key: const ValueKey('compare-scroll'),
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: width,
              child: Column(children: [
                _StickyRow(
                    scroll: _scroll,
                    label: const SizedBox.shrink(),
                    cells: [
                      for (var i = 0; i < n; i++)
                        _ProductHead(
                            product: table.products[i],
                            cheapest: table.cheapestIndex == i),
                    ],
                    colW: colW),
                if (rows.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(Ar.compareNoDiff,
                        textAlign: TextAlign.center, style: context.wex.bodyS),
                  ),
                for (final r in rows)
                  _StickyRow(
                    scroll: _scroll,
                    colW: colW,
                    label: _LabelCell(row: r),
                    cells: [
                      for (var i = 0; i < n; i++)
                        _ValueCell(
                            row: r,
                            product: table.products[i],
                            value: r.values[i]),
                    ],
                  ),
              ]),
            ),
          );
        }),
      ],
    );
  }
}

/// One table row: product cells in the scrolling pane and the label pinned to the start edge
/// (it is translated by the scroll offset, so every row keeps the height of its tallest cell).
class _StickyRow extends StatelessWidget {
  final ScrollController scroll;
  final Widget label;
  final List<Widget> cells;
  final double colW;
  const _StickyRow(
      {required this.scroll,
      required this.label,
      required this.cells,
      required this.colW});

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Stack(children: [
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(width: _labelW),
          for (final c in cells) SizedBox(width: colW, child: c),
        ]),
      ),
      PositionedDirectional(
        start: 0,
        top: 0,
        bottom: 0,
        width: _labelW,
        // Flow repaints on scroll without a rebuild, so the pinned label never lags a frame.
        child: Flow(
          delegate: _PinDelegate(scroll, rtl),
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: context.wex.bg,
                border:
                    BorderDirectional(end: BorderSide(color: context.wex.line)),
              ),
              child: label,
            ),
          ],
        ),
      ),
    ]);
  }
}

/// Two lines at the current text scale plus padding: the tallest a label cell can be, so the
/// pinned label never needs more height than the row gives it.
double _rowMinHeight(BuildContext context) {
  final st = context.wex.label;
  final line = MediaQuery.textScalerOf(context)
      .scale((st.fontSize ?? 12) * (st.height ?? 1.4));
  return 20 + 2 * line;
}

class _LabelCell extends StatelessWidget {
  final CompareRow row;
  const _LabelCell({required this.row});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 8, 10),
        child: Text(row.label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.wex.label),
      );
}

class _ValueCell extends StatelessWidget {
  final CompareRow row;
  final CompareProduct product;
  final String? value;
  const _ValueCell(
      {required this.row, required this.product, required this.value});

  @override
  Widget build(BuildContext context) {
    // The API text already carries the unit ("16 GB").
    final text = cellText(value);
    return Semantics(
      container: true,
      label:
          '${product.item.title.full}، ${row.label}، $text${row.different ? '، ${Ar.compareDifferent}' : ''}',
      excludeSemantics: true,
      child: Container(
        constraints: BoxConstraints(minHeight: _rowMinHeight(context)),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: row.different ? context.wex.accentSoft : null,
          border: Border(bottom: BorderSide(color: context.wex.line)),
        ),
        child: Text(text,
            style: WexText.bodyS.copyWith(
                color: value == null || value!.trim().isEmpty
                    ? context.wex.muted
                    : context.wex.text,
                fontWeight: row.different ? FontWeight.w600 : FontWeight.w400)),
      ),
    );
  }
}

class _ProductHead extends ConsumerWidget {
  final CompareProduct product;
  final bool cheapest;
  const _ProductHead({required this.product, required this.cheapest});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = product.item;
    final name = p.title.full;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              container: true,
              label:
                  '$name، ${formatMoney(p.priceSdg)}${cheapest ? '، ${Ar.compareCheapest}' : ''}',
              excludeSemantics: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(Radii.card),
                onTap: () => context.push('/products/${p.slug}'),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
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
                              tooltip: Ar.compareRemoveColumn,
                              icon: Icon(LucideIcons.circleX,
                                  size: 22, color: context.wex.text),
                              onPressed: () => ref
                                  .read(compareControllerProvider.notifier)
                                  .remove(p.id),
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
            const SizedBox(height: 8),
            SecondaryButton(
              Ar.compareAddToCart,
              compact: true,
              onPressed: p.isOutOfStock
                  ? null
                  : () {
                      ref.read(cartControllerProvider.notifier).addListItem(p);
                      AppToast.success(context, Ar.added);
                    },
            ),
          ]),
    );
  }
}

/// Paints its one child shifted by the horizontal scroll offset (mirrored in RTL).
class _PinDelegate extends FlowDelegate {
  final ScrollController scroll;
  final bool rtl;
  _PinDelegate(this.scroll, this.rtl) : super(repaint: scroll);

  @override
  void paintChildren(FlowPaintingContext context) {
    final off = scroll.hasClients ? scroll.offset : 0.0;
    context.paintChild(0,
        transform: Matrix4.translationValues(rtl ? -off : off, 0, 0));
  }

  @override
  bool shouldRepaint(_PinDelegate old) =>
      old.scroll != scroll || old.rtl != rtl;
}
