import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/x_theme.dart';

/// Ambient aurora gradient canvas so frosted glass surfaces catch subtle color.
class AmbientBackdrop extends StatelessWidget {
  final Widget child;
  const AmbientBackdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final xc = XColors(isDark);

    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: xc.bg),
        // Top-left blue/cyan orb
        Positioned(
          top: -110,
          left: -90,
          child: _GlowOrb(
            size: 320,
            color: (isDark ? XTheme.blue : const Color(0xFF60A5FA))
                .withValues(alpha: isDark ? 0.24 : 0.30),
          ),
        ),
        // Mid-right indigo orb
        Positioned(
          top: 180,
          right: -120,
          child: _GlowOrb(
            size: 340,
            color: (isDark ? XTheme.indigo : const Color(0xFFA78BFA))
                .withValues(alpha: isDark ? 0.20 : 0.26),
          ),
        ),
        // Bottom-left emerald/cyan orb
        Positioned(
          bottom: -100,
          left: -40,
          child: _GlowOrb(
            size: 300,
            color: (isDark ? XTheme.green : const Color(0xFF67E8F9))
                .withValues(alpha: isDark ? 0.14 : 0.26),
          ),
        ),
        child,
      ],
    );
  }
}

class _GlowOrb extends StatelessWidget {
  final double size;
  final Color color;

  const _GlowOrb({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              color,
              color.withValues(alpha: 0),
            ],
          ),
        ),
      ),
    );
  }
}

/// Real BackdropFilter frosted glass container for floating chrome & overlays.
class GlassPanel extends StatelessWidget {
  final Widget child;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double blur;
  final bool strong;

  const GlassPanel({
    super.key,
    required this.child,
    this.borderRadius,
    this.padding,
    this.margin,
    this.blur = 18,
    this.strong = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final xc = XColors(isDark);
    final radius = borderRadius ?? BorderRadius.circular(20);

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.32 : 0.08),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: radius,
              color: strong ? xc.glassBarFill : xc.glassFill,
              border: Border.all(color: xc.glassBorder, width: 1),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// High-performance translucent glass card for scrollable feeds.
class GlassCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double radius;

  const GlassCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding,
    this.margin,
    this.radius = 20,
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
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [
                  Colors.white.withValues(alpha: 0.095),
                  Colors.white.withValues(alpha: 0.045),
                ]
              : [
                  Colors.white.withValues(alpha: 0.86),
                  Colors.white.withValues(alpha: 0.62),
                ],
        ),
        border: Border.all(color: xc.glassBorder, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.24 : 0.05),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: br,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          splashColor: XTheme.blue.withValues(alpha: 0.12),
          highlightColor: XTheme.blue.withValues(alpha: 0.06),
          child: Padding(
            padding: padding ?? const EdgeInsets.all(14),
            child: child,
          ),
        ),
      ),
    );
  }
}
