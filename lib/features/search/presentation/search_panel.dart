import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/typography.dart';
import '../../../core/strings.dart';
import '../../../ui/app_scaffold.dart';
import '../../../ui/icons.dart';
import 'search_controllers.dart';

/// Shown instead of the results while the search field has focus: recent searches when the field
/// is empty, suggestions (products, brands) once two characters are typed.
class SearchPanel extends ConsumerWidget {
  final String text;
  final ValueChanged<String> onSearch;
  final ValueChanged<String> onProduct;
  final ValueChanged<String> onBrand;
  const SearchPanel({
    super.key,
    required this.text,
    required this.onSearch,
    required this.onProduct,
    required this.onBrand,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final q = text.trim();
    final recent = ref.watch(recentSearchesProvider);
    final sug = ref.watch(suggestionsControllerProvider);
    final children = <Widget>[];

    if (q.length < 2) {
      if (recent.isNotEmpty) {
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 8, 0),
          child: Row(children: [
            Expanded(child: Text(Ar.searchRecent, style: context.wex.label)),
            TextButton(
                onPressed: () =>
                    ref.read(recentSearchesProvider.notifier).clear(),
                child: const Text(Ar.searchClearRecent)),
          ]),
        ));
        for (final t in recent) {
          children.add(_Row(
            icon: LucideIcons.history,
            text: t,
            onTap: () => onSearch(t),
            trailing: SizedBox(
              width: 44,
              height: 44,
              child: IconButton(
                tooltip: Ar.searchRemoveRecent(t),
                icon: const Icon(LucideIcons.x, size: 18),
                onPressed: () =>
                    ref.read(recentSearchesProvider.notifier).remove(t),
              ),
            ),
          ));
        }
      }
    } else {
      children.add(_Row(
          icon: LucideIcons.search,
          text: Ar.searchFor('«$q»'),
          onTap: () => onSearch(q)));
      if (sug.loading && sug.suggestions.isEmpty) {
        children.add(const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(minHeight: 2)));
      }
      for (final b in sug.suggestions.brands) {
        children.add(_Row(
            icon: LucideIcons.tag,
            text: '${Ar.searchBrandPrefix}: ${b.name}',
            onTap: () => onBrand(b.slug)));
      }
      for (final p in sug.suggestions.products) {
        children.add(_Row(
            icon: LucideIcons.laptop,
            text: p.name,
            ltr: RegExp(r'^[\x00-\x7F\s]+$').hasMatch(p.name.trim()),
            onTap: () => onProduct(p.slug)));
      }
    }

    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: AppScaffold.listPadding(context, top: 4, horizontal: 0),
      children: children,
    );
  }
}

class _Row extends StatelessWidget {
  final IconData icon;
  final String text;
  final VoidCallback onTap;
  final Widget? trailing;
  final bool ltr;
  const _Row(
      {required this.icon,
      required this.text,
      required this.onTap,
      this.trailing,
      this.ltr = false});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              Icon(icon, size: 20, color: context.wex.muted),
              const SizedBox(width: 12),
              Expanded(
                  child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textDirection: ltr ? TextDirection.ltr : null,
                    textAlign: TextAlign.start,
                    style: WexText.body),
              )),
              if (trailing != null) trailing!,
            ]),
          ),
        ),
      );
}
