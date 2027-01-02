import 'dart:async';

import 'gitget_cache_manager.dart';

/// Downloads upcoming images into the shared disk cache ahead of display,
/// bounded to a few concurrent requests so it never starves visible images.
class ImagePrefetcher {
  ImagePrefetcher._();

  static final ImagePrefetcher instance = ImagePrefetcher._();
  static const int _maxConcurrent = 3;

  final List<String> _queue = [];
  final Set<String> _seen = {};
  int _running = 0;

  void enqueue(Iterable<String> urls) {
    for (final raw in urls) {
      final url = raw.trim();
      if (url.isEmpty || !_seen.add(url)) continue;
      _queue.add(url);
    }
    _pump();
  }

  void _pump() {
    while (_running < _maxConcurrent && _queue.isNotEmpty) {
      final url = _queue.removeAt(0);
      _running++;
      unawaited(_download(url));
    }
  }

  Future<void> _download(String url) async {
    try {
      await GitGetCacheManager.instance.downloadFile(url);
    } catch (_) {
      // Prefetch is best-effort; failures are handled by the widget later.
    } finally {
      _running--;
      _pump();
    }
  }
}
