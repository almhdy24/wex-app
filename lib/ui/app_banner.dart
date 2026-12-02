import 'package:flutter/material.dart';

import '../core/design/palette.dart';
import '../core/design/typography.dart';
import '../core/logging/app_log.dart';
import '../core/strings.dart';
import 'icons.dart';

enum BannerTone { info, warning, success, danger }

/// Background / foreground of a banner tone. Both pairs come from the semantic palette, whose
/// contrast is asserted (>= 4.5:1, light and dark) in test/app_banner_test.dart.
(Color bg, Color fg) bannerColors(WexPalette p, BannerTone tone) =>
    switch (tone) {
      BannerTone.info => (p.primarySoft, p.onPrimarySoft),
      BannerTone.warning => (p.accentSoft, p.accentInk),
      BannerTone.success => (p.successBg, p.successText),
      BannerTone.danger => (p.dangerBg, p.dangerText),
    };

/// The one in-app banner. Contract:
///  - at most one is visible at a time (the host picks it; see activeBannerProvider);
///  - it sits in the layout (the shell Column directly above the bottom nav), never in an
///    overlay and never positioned;
///  - it renders only when [title] or [body] has text; otherwise nothing is built, so there is
///    never an empty panel with a close button (a debug log reports the offending caller);
///  - the X (when [onClose] is set) closes it; the caller persists the dismissal by id.
class AppBanner extends StatelessWidget {
  final BannerTone tone;
  final IconData? icon;
  final String? title;
  final String? body;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onClose;

  /// Slim progress line under the text (download): [progress] 0..1, null = indeterminate.
  final bool showProgress;
  final double? progress;

  /// Add the bottom safe-area inset (use when nothing sits below the banner).
  final bool safeBottom;
  const AppBanner({
    super.key,
    this.tone = BannerTone.info,
    this.icon,
    this.title,
    this.body,
    this.actionLabel,
    this.onAction,
    this.onClose,
    this.showProgress = false,
    this.progress,
    this.safeBottom = false,
  });

  static bool hasText(String? s) => s != null && s.trim().isNotEmpty;

  /// True when there is something to show.
  bool get hasContent => hasText(title) || hasText(body);

  @override
  Widget build(BuildContext context) {
    if (!hasContent) {
      assert(() {
        AppLog.w('AppBanner built without title or body: skipped');
        return true;
      }());
      return const SizedBox.shrink();
    }
    final (bg, fg) = bannerColors(context.wex, tone);
    final hasAction = hasText(actionLabel) && onAction != null;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Material(
        color: bg,
        child: SafeArea(
          top: false,
          bottom: safeBottom,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 4, 6),
              child: Row(children: [
                if (icon != null) ...[
                  Icon(icon, size: 20, color: fg),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (hasText(title))
                          Text(title!.trim(),
                              style: WexText.body.copyWith(
                                  color: fg, fontWeight: FontWeight.w600)),
                        if (hasText(body))
                          Text(body!.trim(),
                              style: WexText.bodyS.copyWith(color: fg)),
                        if (showProgress)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: LinearProgressIndicator(
                                key: const Key('banner-progress'),
                                value: progress,
                                minHeight: 3,
                                color: fg,
                                backgroundColor: fg.withValues(alpha: 0.2)),
                          ),
                      ]),
                ),
                if (hasAction)
                  TextButton(
                    style: TextButton.styleFrom(
                        foregroundColor: fg, minimumSize: const Size(48, 48)),
                    onPressed: onAction,
                    child: Text(actionLabel!.trim(),
                        style: WexText.body
                            .copyWith(color: fg, fontWeight: FontWeight.w600)),
                  ),
                if (onClose != null)
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: IconButton(
                      tooltip: Ar.close,
                      onPressed: onClose,
                      icon: Icon(LucideIcons.x, size: 20, color: fg),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
