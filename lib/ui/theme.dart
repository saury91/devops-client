import 'package:flutter/material.dart';

/// Design tokens ported 1:1 from the previous Tauri client (src/css/styles.css).
class AppColors {
  static const bg = Color(0xFF0B1120);
  static const surface = Color(0xFF0F1B2E);
  static const surfaceTop = Color(0xFF12203A);

  static const fill1 = Color.fromRGBO(255, 255, 255, 0.045);
  static const fill2 = Color.fromRGBO(255, 255, 255, 0.075);
  static const fill3 = Color.fromRGBO(255, 255, 255, 0.11);

  static const text = Color(0xFFE6EDF7);
  static const text2 = Color(0xFF9DB0C7);
  static const text3 = Color(0xFF6C7F97);

  static const accent = Color(0xFF00E5FF);
  static const accentStrong = Color(0xFF2AECFF);
  static const accentDeep = Color(0xFF00BED8);
  static const accentInk = Color(0xFF04161D);
  static const accentTint = Color.fromRGBO(0, 229, 255, 0.12);
  static const accentLine = Color.fromRGBO(0, 229, 255, 0.45);

  static const success = Color(0xFF3BF4A0);
  static const warn = Color(0xFFFFC24B);
  static const danger = Color(0xFFFF6B66);

  static const hairline = Color.fromRGBO(148, 163, 184, 0.14);
  static const hairlineSoft = Color.fromRGBO(148, 163, 184, 0.075);

  /// RGB triple used by the monitor ball (switches to amber on heartbeat fail).
  static const ballRgb = (0, 229, 255);
  static const ballFailRgb = (255, 194, 75);
}

class AppFonts {
  static const display = 'Inter';
  static const mono = 'JetBrains Mono';

  static const displayFallback = [
    '-apple-system',
    'BlinkMacSystemFont',
    'Segoe UI Variable Text',
    'Segoe UI',
    'PingFang SC',
    'Microsoft YaHei UI',
    'Microsoft YaHei',
    'sans-serif',
  ];

  static const monoFallback = [
    'ui-monospace',
    'SF Mono',
    'Cascadia Mono',
    'Consolas',
    'Liberation Mono',
    'monospace',
  ];
}

/// Display-font text style helper.
TextStyle hudDisplay({
  double size = 13,
  FontWeight weight = FontWeight.w400,
  Color? color,
  double? letterSpacing,
  double? height,
  TextDecoration decoration = TextDecoration.none,
  Color? decorationColor,
  double? decorationThickness,
}) => TextStyle(
  fontFamily: AppFonts.display,
  fontFamilyFallback: AppFonts.displayFallback,
  fontSize: size,
  fontWeight: weight,
  color: color ?? AppColors.text,
  letterSpacing: letterSpacing,
  height: height,
  decoration: decoration,
  decorationColor: decorationColor,
  decorationThickness: decorationThickness,
);

/// Monospace text style helper (JetBrains Mono in the old client).
TextStyle hudMono({
  double size = 11,
  FontWeight weight = FontWeight.w400,
  Color? color,
  double? letterSpacing,
  double? height,
  TextDecoration decoration = TextDecoration.none,
  Color? decorationColor,
  double? decorationThickness,
}) => TextStyle(
  fontFamily: AppFonts.mono,
  fontFamilyFallback: AppFonts.monoFallback,
  fontSize: size,
  fontWeight: weight,
  color: color ?? AppColors.text3,
  letterSpacing: letterSpacing,
  height: height,
  decoration: decoration,
  decorationColor: decorationColor,
  decorationThickness: decorationThickness,
);

/// Old CSS easings.
class AppCurves {
  static const spring = Cubic(0.34, 1.4, 0.5, 1);
  static const out = Cubic(0.22, 1, 0.36, 1);
  static const std = Cubic(0.4, 0, 0.2, 1);
}

ThemeData buildAppTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: AppColors.surface,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: Colors.transparent,
    focusColor: Colors.transparent,
    dividerColor: AppColors.hairlineSoft,
    fontFamily: AppFonts.display,
    fontFamilyFallback: AppFonts.displayFallback,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: AppColors.accent,
      selectionColor: AppColors.accent.withValues(alpha: 0.25),
      selectionHandleColor: AppColors.accent,
    ),
    colorScheme: const ColorScheme.dark(
      primary: AppColors.accent,
      onPrimary: AppColors.accentInk,
      secondary: AppColors.accent,
      surface: AppColors.surface,
      onSurface: AppColors.text,
      error: AppColors.danger,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: Color.fromRGBO(20, 32, 52, 0.94),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.hairline),
      ),
      textStyle: hudDisplay(size: 11, color: AppColors.text),
      waitDuration: const Duration(milliseconds: 500),
    ),
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: AppColors.text,
      displayColor: AppColors.text,
      fontFamily: AppFonts.display,
    ),
  );
}
