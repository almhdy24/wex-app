import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/design/palette.dart';
import '../../core/design/spacing.dart';
import '../../core/network/app_config.dart';
import '../../l10n/tr.dart';
import '../../ui/icons.dart';
import '../account/presentation/account_widgets.dart'
    show openPolicyRoute, policyRouteOf;

/// Policy page a trust point opens when the server sent no `target`: returns, payment terms,
/// delivery, in the order of the three default points.
const _fallbackTargets = ['returns', 'terms', 'delivery'];

/// The owner's three points, used when `/app-config` sends none: returns, payment, delivery.
List<TrustPoint> defaultTrustPoints() => [
      TrustPoint(tr('trust.returns'), '', 'shield-check', 'returns'),
      TrustPoint(tr('trust.payment'), '', 'landmark', 'terms'),
      TrustPoint(tr('trust.delivery'), '', 'truck', 'delivery'),
    ];

/// 3-up trust strip from `/app-config` `trust_points` (the owner's defaults when it sends none).
/// Three equal-height cells: icon and the TITLE only, on one line scaled to fit (no subtitle, no
/// address, never an ellipsis). Each point opens its policy page (the URL comes from
/// `policy_urls`); a cell is at least 44 dp tall.
class TrustStrip extends ConsumerWidget {
  /// Opens a route (`/policy/<slug>`, the in-app reader) or an https link; tests replace it.
  final void Function(String route)? onOpen;
  const TrustStrip({super.key, this.onOpen});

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
    final points =
        config.trustPoints.isEmpty ? defaultTrustPoints() : config.trustPoints;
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
                  label: points[i].title,
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: () {
                      final route = policyRouteOf(
                          config,
                          points[i].target.isEmpty
                              ? _fallbackTargets[i % 3]
                              : points[i].target);
                      if (route == null) return;
                      final custom = onOpen;
                      custom != null
                          ? custom(route)
                          : openPolicyRoute(context, ref, route);
                    },
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 12),
                        child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(_icon(points[i].icon, i),
                                  size: 22, color: context.wex.primary),
                              const SizedBox(height: 8),
                              SizedBox(
                                width: double.infinity,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(points[i].title,
                                      maxLines: 1,
                                      softWrap: false,
                                      textAlign: TextAlign.center,
                                      style: context.wex.label
                                          .copyWith(color: context.wex.text)),
                                ),
                              ),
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
