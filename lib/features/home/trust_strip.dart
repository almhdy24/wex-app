import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/design/palette.dart';
import '../../core/design/spacing.dart';
import '../../ui/icons.dart';
import '../account/presentation/account_widgets.dart' show openPolicy;

/// Policy page a trust point opens when the server sent no `target`: returns, payment terms,
/// delivery, in the order of the three default points.
const _fallbackTargets = ['returns', 'terms', 'delivery'];

/// 3-up trust strip from `/app-config` `trust_points`. Each point opens its policy page (the
/// URL comes from `policy_urls`); a point is at least 44 dp tall. Nothing is drawn without points.
class TrustStrip extends ConsumerWidget {
  /// Opens a policy URL (path or https link); tests replace it.
  final void Function(String url) onOpen;
  const TrustStrip({super.key, this.onOpen = openPolicy});

  static IconData _icon(String key, int i) => switch (key) {
        'lock' || 'price_lock' => LucideIcons.lock,
        'truck' || 'delivery' => LucideIcons.truck,
        'shield' || 'shield-check' || 'warranty' => LucideIcons.shieldCheck,
        'landmark' || 'bank' => LucideIcons.landmark,
        'badge' || 'imported' => LucideIcons.badgeCheck,
        _ => const [
            LucideIcons.shieldCheck,
            LucideIcons.landmark,
            LucideIcons.truck
          ][i % 3],
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(appConfigProvider.select((s) => s.config));
    final points = config.trustPoints;
    if (points.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: context.wex.surface,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: context.wex.line),
        ),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < points.length; i++) ...[
              if (i > 0) const VerticalDivider(width: 1),
              Expanded(
                child: Semantics(
                  button: true,
                  label: [points[i].title, points[i].body]
                      .where((e) => e.isNotEmpty)
                      .join('\u060C '),
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: () => onOpen(config.policyUrl(
                        points[i].target.isEmpty
                            ? _fallbackTargets[i % 3]
                            : points[i].target)),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 12),
                        child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(_icon(points[i].icon, i),
                                  size: 22, color: context.wex.primary),
                              const SizedBox(height: 8),
                              Text(points[i].title,
                                  textAlign: TextAlign.center,
                                  style: context.wex.label
                                      .copyWith(color: context.wex.text)),
                              if (points[i].body.isNotEmpty)
                                Text(points[i].body,
                                    textAlign: TextAlign.center,
                                    style: context.wex.label),
                            ]),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}
