import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/x_theme.dart';

/// Solid grouped background (content layer). Apple's rule: no decorative
/// gradients or glass behind content — depth comes from surfaces and spacing.
class AmbientBackdrop extends StatelessWidget {
  final Widget child;
  const AmbientBackdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ColoredBox(color: XColors(isDark).bg, child: child);
  }
}

/// Translucent material for the functional layer only: floating tab bar,
/// navigation bars and action bars. Regular blur 24, ~72% fill, hairline edge.
class GlassPanel extends StatelessWidget {
  final Widget child;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double blur;
  final bool strong;
  final bool shadow;

  const GlassPanel({
    super.key,
    required this.child,
    this.borderRadius,
    this.padding,
    this.margin,
    this.blur = 24,
    this.strong = true,
    this.shadow = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final xc = XColors(isDark);
    final radius = borderRadius ?? BorderRadius.circular(28);
    final highContrast = MediaQuery.of(context).highContrast;
    final fill = highContrast
        ? xc.cell
        : (isDark ? const Color(0xB81C1C1E) : const Color(0xC7FFFFFF));

    final content = Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: radius,
        color: fill,
        border: Border.all(
          color: highContrast
              ? xc.separator
              : (isDark
                  ? Colors.white.withValues(alpha: 0.10)
                  : Colors.white.withValues(alpha: 0.65)),
          width: 0.5,
        ),
      ),
      child: child,
    );

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: shadow
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.40 : 0.08),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: highContrast
            ? content
            : BackdropFilter(
                filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                child: content,
              ),
      ),
    );
  }
}

/// Solid content card. Opaque surface, concentric 22 radius, hairline border
/// and a very soft shadow in light mode only.
class SurfaceCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double radius;
  final bool elevated;

  const SurfaceCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding,
    this.margin,
    this.radius = 22,
    this.elevated = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final xc = XColors(isDark);
    final br = BorderRadius.circular(radius);

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: br,
        color: xc.cell,
        border: Border.all(color: xc.hairline, width: 0.5),
        boxShadow: elevated
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.04),
                  blurRadius: 14,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: br,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: br,
          splashColor: Colors.transparent,
          highlightColor: xc.fill.withValues(alpha: 0.35),
          child: Padding(
            padding: padding ?? const EdgeInsets.all(16),
            child: child,
          ),
        ),
      ),
    );
  }
}
