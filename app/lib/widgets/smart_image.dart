import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../utils/gitget_cache_manager.dart';
import '../utils/image_host_stats.dart';

/// Displays the first working image from an ordered list of candidate URLs.
///
/// Used to try the pre-compressed jsDelivr WebP first, then automatically fall
/// back to the remote image (via wsrv.nl) if the CDN copy is missing or fails.
/// Failed hosts are demoted for the rest of the session so later images skip
/// the slow mirror straight away.
class SmartImage extends StatefulWidget {
  final List<String> urls;
  final BoxFit fit;
  final int? memCacheWidth;
  final int? memCacheHeight;
  final Duration fadeInDuration;
  final Widget? placeholder;
  final Widget? errorWidget;

  const SmartImage({
    super.key,
    required this.urls,
    this.fit = BoxFit.cover,
    this.memCacheWidth,
    this.memCacheHeight,
    this.fadeInDuration = Duration.zero,
    this.placeholder,
    this.errorWidget,
  });

  @override
  State<SmartImage> createState() => _SmartImageState();
}

class _SmartImageState extends State<SmartImage> {
  int _index = 0;

  static bool _sameUrls(List<String> a, List<String> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void didUpdateWidget(covariant SmartImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_sameUrls(oldWidget.urls, widget.urls)) {
      _index = 0;
    }
  }

  void _advance(int failedIndex, String failedUrl) {
    if (!mounted || failedIndex != _index) return;
    ImageHostStats.recordFailure(failedUrl);
    if (_index + 1 < widget.urls.length) {
      setState(() => _index++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final urls = ImageHostStats.rank(
      widget.urls.where((u) => u.trim().isNotEmpty).toList(growable: false),
    );
    if (urls.isEmpty) {
      return widget.errorWidget ?? const SizedBox.shrink();
    }
    final idx = _index.clamp(0, urls.length - 1);
    final url = urls[idx];
    final fallback = widget.placeholder ?? const SizedBox.shrink();

    return CachedNetworkImage(
      key: ValueKey(url),
      cacheManager: GitGetCacheManager.instance,
      imageUrl: url,
      fit: widget.fit,
      memCacheWidth: widget.memCacheWidth,
      memCacheHeight: widget.memCacheHeight,
      maxWidthDiskCache: widget.memCacheWidth,
      maxHeightDiskCache: widget.memCacheHeight,
      fadeInDuration: widget.fadeInDuration,
      fadeOutDuration: Duration.zero,
      placeholder: (_, __) => fallback,
      errorWidget: (_, __, ___) {
        if (idx < urls.length - 1) {
          // Schedule the fallback swap after this build frame.
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _advance(idx, url),
          );
          return fallback;
        }
        ImageHostStats.recordFailure(url);
        return widget.errorWidget ?? const SizedBox.shrink();
      },
    );
  }
}
