import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Apple HIG inspired design tokens for GitGet.
///
/// Content layer: opaque grouped background + solid cards.
/// Functional layer (tab bar, floating bars): translucent material via [GlassPanel].
class XTheme {
  // System accent / semantic colors (light values; dark counterparts below).
  static const Color blue = Color(0xFF007AFF);
  static const Color blueDark = Color(0xFF0A84FF);
  static const Color green = Color(0xFF34C759);
  static const Color greenDark = Color(0xFF30D158);
  static const Color orange = Color(0xFFFF9500);
  static const Color orangeDark = Color(0xFFFF9F0A);
  static const Color red = Color(0xFFFF3B30);
  static const Color redDark = Color(0xFFFF453A);

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final xc = XColors(isDark);

    final scheme = ColorScheme(
      brightness: brightness,
      primary: xc.accent,
      onPrimary: Colors.white,
      secondary: xc.accent,
      onSecondary: Colors.white,
      error: xc.red,
      onError: Colors.white,
      surface: xc.bg,
      onSurface: xc.textPrimary,
      onSurfaceVariant: xc.textSecondary,
      outline: xc.separator,
      outlineVariant: xc.hairline,
      surfaceContainerHighest: xc.cell,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: xc.bg,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
      visualDensity: VisualDensity.standard,
    );

    final textTheme = base.textTheme
        .copyWith(
          // iOS Dynamic Type scale (pt).
          headlineMedium: TextStyle(
            fontSize: 34,
            height: 41 / 34,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
            color: xc.textPrimary,
          ),
          titleLarge: TextStyle(
            fontSize: 17,
            height: 22 / 17,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
            color: xc.textPrimary,
          ),
          titleMedium: TextStyle(
            fontSize: 17,
            height: 22 / 17,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
            color: xc.textPrimary,
          ),
          bodyLarge: TextStyle(
            fontSize: 16,
            height: 21 / 16,
            letterSpacing: -0.1,
            color: xc.textPrimary,
          ),
          bodyMedium: TextStyle(
            fontSize: 15,
            height: 20 / 15,
            letterSpacing: -0.1,
            color: xc.textPrimary,
          ),
          bodySmall: TextStyle(
            fontSize: 13,
            height: 18 / 13,
            color: xc.textSecondary,
          ),
          labelLarge: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: xc.textPrimary,
          ),
          labelSmall: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: xc.textSecondary,
          ),
        )
        .apply(
          bodyColor: xc.textPrimary,
          displayColor: xc.textPrimary,
        );

    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: xc.bg,
        foregroundColor: xc.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle:
            isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      ),
      dividerTheme: DividerThemeData(
        color: xc.separator,
        thickness: 0.5,
        space: 1,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
          TargetPlatform.linux: CupertinoPageTransitionsBuilder(),
        },
      ),
    );
  }
}

/// Semantic colors resolved for the current appearance, following Apple's
/// system color roles (grouped background, secondary grouped background,
/// label / secondaryLabel / tertiaryLabel, separator, system fills).
class XColors {
  final bool isDark;
  const XColors(this.isDark);

  /// systemGroupedBackground
  Color get bg => isDark ? const Color(0xFF000000) : const Color(0xFFF2F2F7);

  /// secondarySystemGroupedBackground — solid card surface on [bg].
  Color get cell => isDark ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF);

  /// systemFill / quaternarySystemFill equivalent for fields, tracks, tiles.
  Color get fill => isDark ? const Color(0x5C787880) : const Color(0x1F787880);

  /// separator (opaque-ish hairline for list separators).
  Color get separator =>
      isDark ? const Color(0x99545458) : const Color(0x4A3C3C43);

  /// Subtle card border.
  Color get hairline => isDark
      ? Colors.white.withValues(alpha: 0.08)
      : Colors.black.withValues(alpha: 0.05);

  /// label
  Color get textPrimary =>
      isDark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);

  /// secondaryLabel
  Color get textSecondary =>
      isDark ? const Color(0x99EBEBF5) : const Color(0xBA3C3C43);

  /// tertiaryLabel — decoration / chevrons only, never body text.
  Color get textTertiary =>
      isDark ? const Color(0x4DEBEBF5) : const Color(0x4D3C3C43);

  /// System accent.
  Color get accent => isDark ? XTheme.blueDark : XTheme.blue;
  Color get green => isDark ? XTheme.greenDark : XTheme.green;
  Color get orange => isDark ? XTheme.orangeDark : XTheme.orange;
  Color get red => isDark ? XTheme.redDark : XTheme.red;

  // Legacy aliases kept for widgets that still reference the old names.
  Color get glassBorder => hairline;
  Color get glassFill => cell;
  Color get glassBarFill =>
      isDark ? const Color(0xB81C1C1E) : const Color(0xB8FFFFFF);
  Color get surface => fill;
  Color get border => separator;
}
