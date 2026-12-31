import 'package:flutter/material.dart';

import '../theme/x_theme.dart';

/// Gentle pulsing wrapper used by loading placeholders.
class SkeletonPulse extends StatefulWidget {
  final Widget child;

  const SkeletonPulse({super.key, required this.child});

  @override
  State<SkeletonPulse> createState() => _SkeletonPulseState();
}

class _SkeletonPulseState extends State<SkeletonPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 0.9).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      ),
      child: widget.child,
    );
  }
}

class _Bone extends StatelessWidget {
  final double? width;
  final double height;
  final double radius;

  const _Bone({this.width, required this.height, this.radius = 8});

  @override
  Widget build(BuildContext context) {
    final xc = XColors(Theme.of(context).brightness == Brightness.dark);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: xc.fill,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// Placeholder card that mirrors the layout of [RepoCard].
class RepoCardSkeleton extends StatelessWidget {
  const RepoCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final xc = XColors(Theme.of(context).brightness == Brightness.dark);
    return SkeletonPulse(
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: xc.cell,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Row(
              children: [
                _Bone(width: 40, height: 40, radius: 20),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Bone(width: 150, height: 15),
                      SizedBox(height: 8),
                      _Bone(width: 90, height: 11),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 14),
            _Bone(width: double.infinity, height: 12),
            SizedBox(height: 7),
            _Bone(width: 220, height: 12),
            SizedBox(height: 14),
            AspectRatio(
              aspectRatio: 16 / 9,
              child: _Bone(
                width: double.infinity,
                height: double.infinity,
                radius: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A list of skeleton cards for feed loading states.
class RepoFeedSkeleton extends StatelessWidget {
  final int count;

  const RepoFeedSkeleton({super.key, this.count = 3});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < count; i++) const RepoCardSkeleton(),
      ],
    );
  }
}
