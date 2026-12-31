import 'package:flutter/material.dart';

import '../theme/x_theme.dart';

/// A compact iOS-style large title navigation bar.
///
/// Compared with [SliverAppBar.large] (which reserves 152dp of content height
/// above the status bar), this bar only reserves [expandedHeight] (78dp) when
/// expanded, so the large title sits close to the status bar. Scrolling
/// collapses it into a [barHeight] (44dp) compact bar: the large title fades
/// and slides away while a centered 17pt title fades in, and a hairline
/// divider fades in once the bar is fully collapsed.
///
/// Tapping the bar scrolls the enclosing scrollable back to the top.
///
/// When [title] is omitted the bar becomes a slim pinned top strip (only the
/// status bar plus [barHeight]) that keeps [trailing] actions accessible
/// without repeating the page name already shown in the bottom tab bar.
class LargeTitleBar extends StatelessWidget {
  final String? title;

  /// Optional widget pinned to the trailing side of the compact bar row.
  final Widget? trailing;

  /// When true, [trailing] only fades in as the bar collapses.
  final bool trailingRevealsOnCollapse;

  /// Height of the compact (collapsed) bar row, excluding the status bar.
  final double barHeight;

  /// Height of the expanded bar, excluding the status bar.
  final double expandedHeight;

  const LargeTitleBar({
    super.key,
    this.title,
    this.trailing,
    this.trailingRevealsOnCollapse = false,
    this.barHeight = 44,
    this.expandedHeight = 78,
  });

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final hasTitle = title != null && title!.trim().isNotEmpty;
    final effectiveExpanded = hasTitle ? expandedHeight : barHeight;
    return SliverPersistentHeader(
      pinned: true,
      delegate: _LargeTitleBarDelegate(
        title: title,
        hasTitle: hasTitle,
        trailing: trailing,
        trailingRevealsOnCollapse: trailingRevealsOnCollapse,
        topInset: topInset,
        barHeight: barHeight,
        minExtent: topInset + barHeight,
        maxExtent: topInset + effectiveExpanded,
      ),
    );
  }
}

class _LargeTitleBarDelegate extends SliverPersistentHeaderDelegate {
  final String? title;
  final bool hasTitle;
  final Widget? trailing;
  final bool trailingRevealsOnCollapse;
  final double topInset;
  final double barHeight;
  @override
  final double minExtent;
  @override
  final double maxExtent;

  const _LargeTitleBarDelegate({
    required this.title,
    required this.hasTitle,
    required this.trailing,
    required this.trailingRevealsOnCollapse,
    required this.topInset,
    required this.barHeight,
    required this.minExtent,
    required this.maxExtent,
  });

  void _scrollToTop(BuildContext context) {
    final scrollable = Scrollable.maybeOf(context);
    if (scrollable == null) return;
    final position = scrollable.position;
    if (position.pixels <= 0) return;
    position.animateTo(
      0,
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(
      BuildContext context, double shrinkOffset, bool overlapsContent) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final xc = XColors(isDark);

    // With a title the collapse range is expandedHeight - barHeight; without
    // one the bar is already at its minimum height, so fade the hairline in
    // over the first part of the scroll instead.
    final double t;
    if (hasTitle) {
      final range = (maxExtent - minExtent).clamp(1.0, double.infinity);
      t = (shrinkOffset / range).clamp(0.0, 1.0);
    } else {
      final span = maxExtent.clamp(1.0, double.infinity);
      t = (shrinkOffset / span).clamp(0.0, 1.0);
    }

    // Large title fades out during the first half of the collapse; the compact
    // title fades in during the second half.
    final largeOpacity = hasTitle ? (1.0 - t / 0.55).clamp(0.0, 1.0) : 0.0;
    final compactOpacity = hasTitle
        ? Curves.easeOut.transform(
            ((t - 0.45) / 0.55).clamp(0.0, 1.0),
          )
        : 0.0;
    final hairlineOpacity = hasTitle
        ? ((t - 0.9) / 0.1).clamp(0.0, 1.0)
        : (t / 0.25).clamp(0.0, 1.0);

    final largeStyle = theme.textTheme.headlineMedium?.copyWith(
      fontSize: 34,
      height: 41 / 34,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.6,
      color: xc.textPrimary,
    );
    final compactStyle = theme.textTheme.titleLarge?.copyWith(
      fontSize: 17,
      height: 22 / 17,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.2,
      color: xc.textPrimary,
    );

    final trailingOpacity =
        (hasTitle && trailingRevealsOnCollapse) ? compactOpacity : 1.0;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _scrollToTop(context),
      child: ColoredBox(
        color: xc.bg,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Expanded large title, bottom aligned.
            if (hasTitle && largeOpacity > 0)
              Positioned(
                left: 20,
                right: 20,
                bottom: 6,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: largeOpacity,
                    child: Transform.scale(
                      scale: 1 - 0.06 * t,
                      alignment: Alignment.bottomLeft,
                      child: Text(
                        title!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: largeStyle,
                      ),
                    ),
                  ),
                ),
              ),
            // Collapsed compact title, centered in the bar row.
            if (hasTitle)
              Positioned(
                top: topInset,
                left: 64,
                right: 64,
                height: barHeight,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: compactOpacity,
                    child: Center(
                      child: Text(
                        title!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: compactStyle,
                      ),
                    ),
                  ),
                ),
              ),
            if (trailing != null)
              Positioned(
                top: topInset,
                right: 12,
                height: barHeight,
                child: IgnorePointer(
                  ignoring: trailingOpacity < 0.05,
                  child: Opacity(
                    opacity: trailingOpacity,
                    child: Center(widthFactor: 1, child: trailing),
                  ),
                ),
              ),
            // Hairline that fades in once content scrolls under the bar.
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 0.5,
              child: IgnorePointer(
                child: Opacity(
                  opacity: hairlineOpacity,
                  child: ColoredBox(color: xc.separator),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _LargeTitleBarDelegate oldDelegate) {
    return oldDelegate.title != title ||
        oldDelegate.hasTitle != hasTitle ||
        oldDelegate.trailing != trailing ||
        oldDelegate.trailingRevealsOnCollapse != trailingRevealsOnCollapse ||
        oldDelegate.topInset != topInset ||
        oldDelegate.barHeight != barHeight ||
        oldDelegate.minExtent != minExtent ||
        oldDelegate.maxExtent != maxExtent;
  }
}
