import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/design/palette.dart';
import '../../../core/strings.dart';
import '../../../core/utils/launchers.dart';
import '../../../ui/buttons.dart';
import '../../../ui/icons.dart';
import '../../../ui/states.dart';

/// Empty search: category links and a WhatsApp message with the search text, the number coming
/// from /app-config. Filters can be dropped with one tap.
class NoResults extends ConsumerWidget {
  final String search;
  final bool hasFilters;
  final VoidCallback onClearFilters;
  final ValueChanged<String?> onCategory;
  const NoResults({
    super.key,
    required this.search,
    required this.hasFilters,
    required this.onClearFilters,
    required this.onCategory,
  });

  static const categories = [
    ('laptop', Ar.filterLaptops),
    ('phone', Ar.filterPhones),
    ('accessory', Ar.filterAccessories),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final number =
        ref.watch(appConfigProvider.select((s) => s.config.whatsappNumber));
    final term = search.trim();
    return EmptyState(
      icon: LucideIcons.searchX,
      title: Ar.searchNoResultsTitle,
      body: Ar.searchNoResultsBody,
      actionLabel: hasFilters ? Ar.activeFilterClearAll : null,
      onAction: hasFilters ? onClearFilters : null,
      extra: Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(Ar.browseCategories, style: context.wex.label),
          const SizedBox(height: 8),
          Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in categories)
                  ActionChip(
                    label: Text(c.$2),
                    onPressed: () => onCategory(c.$1),
                  ),
              ]),
          if (number.isNotEmpty) ...[
            const SizedBox(height: 16),
            SecondaryButton(Ar.contactWhatsapp,
                icon: LucideIcons.messageCircle,
                expand: false,
                onPressed: () => openWhatsApp(number,
                    text: term.isEmpty ? Ar.waLooking : Ar.waLookingFor(term))),
          ],
        ]),
      ),
    );
  }
}
