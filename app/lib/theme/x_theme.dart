import 'package:flutter/material.dart';

class XTheme {
  static const Color blue = Color(0xFF1D9BF0);
  static const Color indigo = Color(0xFF6366F1);
  static const Color cyan = Color(0xFF22D3EE);
  static const Color pink = Color(0xFFF43F5E);
  static const Color green = Color(0xFF10B981);

  static ThemeData dark() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF060913),
      colorScheme: const ColorScheme.dark(
        primary: blue,
        secondary: indigo,
        surface: Color(0xFF0B1120),
        onSurface: Color(0xFFF1F5F9),
        outline: Color(0x28FFFFFF),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: Color(0xFFF1F5F9),
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      dividerColor: const Color(0x1EFFFFFF),
    );
  }

  static ThemeData light() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: const Color(0xFFEEF2F9),
      colorScheme: const ColorScheme.light(
        primary: blue,
        secondary: indigo,
        surface: Color(0xFFF8FAFC),
        onSurface: Color(0xFF0F172A),
        outline: Color(0x1A0F172A),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: Color(0xFF0F172A),
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      dividerColor: const Color(0x180F172A),
    );
  }
}

class XColors {
  final bool isDark;
  const XColors(this.isDark);

  Color get bg => isDark ? const Color(0xFF060913) : const Color(0xFFEEF2F9);

  /// Frosted glass card fill
  Color get glassFill => isDark
      ? const Color(0xFFFFFFFF).withValues(alpha: 0.065)
      : const Color(0xFFFFFFFF).withValues(alpha: 0.68);

  /// Stronger frosted fill for floating bars / headers
  Color get glassBarFill => isDark
      ? const Color(0xFF0B1120).withValues(alpha: 0.62)
      : const Color(0xFFFFFFFF).withValues(alpha: 0.76);

  /// Subtle recessed fill (pills, quote cards, search input)
  Color get surface => isDark
      ? const Color(0xFFFFFFFF).withValues(alpha: 0.055)
      : const Color(0xFF0F172A).withValues(alpha: 0.045);

  /// Specular 1px glass edge highlight
  Color get glassBorder => isDark
      ? const Color(0xFFFFFFFF).withValues(alpha: 0.14)
      : const Color(0xFFFFFFFF).withValues(alpha: 0.90);

  Color get border => isDark
      ? const Color(0xFFFFFFFF).withValues(alpha: 0.10)
      : const Color(0xFF0F172A).withValues(alpha: 0.08);

  Color get textPrimary =>
      isDark ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A);
  Color get textSecondary =>
      isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
}
