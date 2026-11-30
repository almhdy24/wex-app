import 'package:flutter/material.dart';
import 'colors.g.dart';

/// Semantic colour roles that change between light and dark. Widgets read them through
/// `context.wex`; brand-fixed colours (hero gradient, Google mark, WhatsApp) stay in [WexColors].
@immutable
class WexPalette extends ThemeExtension<WexPalette> {
  final Color bg,
      surface,
      surface2,
      line,
      text,
      muted,
      disabled,
      primary,
      onPrimary,
      primaryPressed,
      primarySoft,
      onPrimarySoft,
      accent,
      onAccent,
      accentSoft,
      accentInk,
      danger,
      dangerBg,
      dangerText,
      success,
      successBg,
      successText,
      inverse,
      onInverse;
  final bool isDark;

  const WexPalette({
    required this.isDark,
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.line,
    required this.text,
    required this.muted,
    required this.disabled,
    required this.primary,
    required this.onPrimary,
    required this.primaryPressed,
    required this.primarySoft,
    required this.onPrimarySoft,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.accentInk,
    required this.danger,
    required this.dangerBg,
    required this.dangerText,
    required this.success,
    required this.successBg,
    required this.successText,
    required this.inverse,
    required this.onInverse,
  });

  static const light = WexPalette(
    isDark: false,
    bg: WexColors.paper,
    surface: WexColors.surface,
    surface2: WexColors.sunken,
    line: WexColors.line,
    text: WexColors.ink900,
    muted: WexColors.muted,
    disabled: WexColors.disabled,
    primary: WexColors.navy600,
    onPrimary: WexColors.surface,
    primaryPressed: WexColors.navy700,
    primarySoft: WexColors.navy50,
    onPrimarySoft: WexColors.navy700,
    accent: WexColors.sun500,
    onAccent: WexColors.ink900,
    accentSoft: WexColors.sun50,
    accentInk: WexColors.sun700,
    danger: WexColors.danger,
    dangerBg: WexColors.dangerBg,
    dangerText: WexColors.dangerText,
    success: WexColors.success,
    successBg: WexColors.successBg,
    successText: WexColors.successText,
    inverse: WexColors.ink900,
    onInverse: WexColors.surface,
  );

  static const dark = WexPalette(
    isDark: true,
    bg: WexDark.bg,
    surface: WexDark.surface,
    surface2: WexDark.surface2,
    line: WexDark.line,
    text: WexDark.text,
    muted: WexDark.muted,
    disabled: WexDark.disabled,
    primary: WexDark.primary,
    onPrimary: WexDark.onPrimary,
    primaryPressed: WexDark.primaryPressed,
    primarySoft: WexDark.primarySoft,
    onPrimarySoft: WexDark.onPrimarySoft,
    accent: WexDark.accent,
    onAccent: WexDark.onAccent,
    accentSoft: WexDark.accentSoft,
    accentInk: WexDark.accentInk,
    danger: WexDark.danger,
    dangerBg: WexDark.dangerBg,
    dangerText: WexDark.dangerText,
    success: WexDark.success,
    successBg: WexDark.successBg,
    successText: WexDark.successText,
    inverse: WexDark.primary,
    onInverse: WexDark.onPrimary,
  );

  /// `inverse`/`onInverse`: selected chips and segments (ink on light, primary on dark).

  /// Hairline borders of tinted surfaces (tags, notification icons, price-lock card).
  Color get primaryLine => isDark ? line : WexColors.navy100;
  Color get accentLine =>
      isDark ? accent.withValues(alpha: 0.4) : WexColors.sun100;

  /// Secondary / caption text styles resolved for the current mode (13/20 and 12/16).
  TextStyle get bodyS => TextStyle(
      fontSize: 13, height: 20 / 13, fontWeight: FontWeight.w400, color: muted);
  TextStyle get label => TextStyle(
      fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w500, color: muted);

  @override
  WexPalette copyWith() => this;

  @override
  WexPalette lerp(ThemeExtension<WexPalette>? other, double t) =>
      other is WexPalette ? (t < 0.5 ? this : other) : this;
}

extension WexContext on BuildContext {
  /// The palette of the current theme (light if none is installed, e.g. in bare widget tests).
  WexPalette get wex =>
      Theme.of(this).extension<WexPalette>() ?? WexPalette.light;
}
