import 'package:flutter/material.dart';
import 'palette.dart';
import 'spacing.dart';
import 'typography.dart';

const kFontFamily = 'IBMPlexSansArabic';

/// Token-driven theme (light or dark). No Material 3 surface tints, no ripples, no card elevation.
ThemeData buildWexTheme({Brightness brightness = Brightness.light}) {
  final p = brightness == Brightness.dark ? WexPalette.dark : WexPalette.light;
  final scheme =
      (p.isDark ? const ColorScheme.dark() : const ColorScheme.light())
          .copyWith(
    primary: p.primary,
    onPrimary: p.onPrimary,
    secondary: p.primary,
    onSecondary: p.onPrimary,
    surface: p.surface,
    onSurface: p.text,
    error: p.danger,
    onError: p.onPrimary,
    outline: p.line,
    surfaceTint: Colors.transparent,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: kFontFamily,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.bg,
    splashFactory: NoSplash.splashFactory,
    highlightColor: p.surface2,
    splashColor: Colors.transparent,
    hoverColor: Colors.transparent,
    extensions: [p],
  );

  RoundedRectangleBorder shape12() => RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Radii.control));
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(Radii.control),
      borderSide: BorderSide(color: c, width: w));

  return base.copyWith(
    textTheme: base.textTheme
        .copyWith(
          displayLarge: WexText.display,
          headlineSmall: WexText.titleL,
          titleLarge: WexText.titleL,
          titleMedium: WexText.titleM,
          bodyLarge: WexText.body,
          bodyMedium: WexText.body,
          bodySmall: WexText.bodyS,
          labelLarge: WexText.titleM.copyWith(fontSize: 15, height: 22 / 15),
          labelMedium: WexText.label,
        )
        .apply(fontFamily: kFontFamily, bodyColor: p.text, displayColor: p.text)
        .copyWith(
          bodySmall: WexText.bodyS.copyWith(color: p.muted),
          labelMedium: WexText.label.copyWith(color: p.muted),
        ),
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg,
      surfaceTintColor: Colors.transparent,
      foregroundColor: p.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: WexText.titleM.copyWith(color: p.text),
    ),
    cardTheme: CardThemeData(
      color: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.card),
        side: BorderSide(color: p.line),
      ),
    ),
    dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(Radii.sheetTop))),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size.fromHeight(52)),
        elevation: const WidgetStatePropertyAll(0),
        shape: WidgetStatePropertyAll(shape12()),
        textStyle: WidgetStatePropertyAll(
            WexText.titleM.copyWith(fontSize: 16, height: 24 / 16)),
        foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.disabled) ? p.disabled : p.onPrimary),
        backgroundColor: WidgetStateProperty.resolveWith((s) {
          if (s.contains(WidgetState.disabled)) return p.surface2;
          if (s.contains(WidgetState.pressed)) return p.primaryPressed;
          return p.primary;
        }),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size.fromHeight(52)),
        elevation: const WidgetStatePropertyAll(0),
        shape: WidgetStatePropertyAll(shape12()),
        side: WidgetStatePropertyAll(BorderSide(color: p.line)),
        foregroundColor: WidgetStatePropertyAll(p.text),
        textStyle: WidgetStatePropertyAll(
            WexText.titleM.copyWith(fontSize: 15, height: 22 / 15)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStatePropertyAll(p.primary),
        shape: WidgetStatePropertyAll(shape12()),
        textStyle: WidgetStatePropertyAll(
            WexText.titleM.copyWith(fontSize: 15, height: 22 / 15)),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: p.surface,
      selectedColor: p.inverse,
      side: BorderSide(color: p.line),
      labelStyle:
          WexText.body.copyWith(fontWeight: FontWeight.w500, color: p.text),
      shape: const StadiumBorder(),
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 12),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: Sp.s16, vertical: 14),
      hintStyle: WexText.body.copyWith(color: p.muted),
      labelStyle: WexText.bodyS.copyWith(color: p.muted),
      errorStyle: WexText.label.copyWith(color: p.dangerText),
      border: border(p.line),
      enabledBorder: border(p.line),
      focusedBorder: border(p.primary, 2),
      errorBorder: border(p.danger),
      focusedErrorBorder: border(p.danger, 2),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.primary),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.primary : p.surface),
      side: BorderSide(color: p.line, width: 1.5),
    ),
    radioTheme: RadioThemeData(fillColor: WidgetStatePropertyAll(p.primary)),
    textSelectionTheme: TextSelectionThemeData(cursorColor: p.primary),
  );
}
