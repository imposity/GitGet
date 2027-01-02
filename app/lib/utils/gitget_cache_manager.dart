import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Shared disk cache for all network images.
///
/// Content-addressed URLs (jsDelivr) never change, so files stay valid for
/// 30 days and a larger object budget keeps repeat opens fully offline.
class GitGetCacheManager {
  GitGetCacheManager._();

  // Same key as cached_network_image's default so images cached by older
  // builds are reused after upgrading.
  static const String key = 'libCachedImageData';

  static final CacheManager instance = CacheManager(
    Config(
      key,
      stalePeriod: const Duration(days: 30),
      maxNrOfCacheObjects: 500,
    ),
  );
}
