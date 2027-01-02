import '../models/repo_item.dart';

/// Helpers to resolve fast, CDN-backed image candidates for mobile loading.
///
/// Priority order:
/// 1. Pre-compressed WebP baked by GitHub Actions and served via jsDelivr
///    (`data/images/...`) — tiny files, same-origin CDN as the JSON.
/// 2. wsrv.nl on-the-fly resize/WebP for anything not pre-cached (e.g. GitHub
///    Search results or repos without a README image).
/// 3. The original URL as a last resort.
class ImageUrlHelper {
  /// jsDelivr mirrors for this repository's `main` branch `data/` directory.
  static const List<String> cdnBases = [
    'https://cdn.jsdelivr.net/gh/imposity/GitGet@data/data',
    'https://fastly.jsdelivr.net/gh/imposity/GitGet@data/data',
  ];

  static const String rawDataBase =
      'https://raw.githubusercontent.com/imposity/GitGet/data/data';

  /// Returns true if the URL is an SVG or known non-photo badge that Flutter's
  /// raster image decoder cannot display efficiently.
  static bool isUnsupportedOrBadge(String url) {
    final lower = url.toLowerCase().trim();
    if (lower.isEmpty) return true;
    final pathOnly = lower.split('?').first;
    if (pathOnly.endsWith('.svg')) return true;
    if (lower.contains('trendshift.io/api/badge') ||
        lower.contains('shields.io') ||
        lower.contains('badgen.net')) {
      return true;
    }
    return false;
  }

  /// Rewrites GitHub avatar URLs to request a sharper bitmap than the 40px
  /// thumbnail embedded in the Trending HTML:
  /// `avatars.githubusercontent.com/u/1?s=40&v=4` -> `?s=200&v=4` and
  /// `github.com/owner.png?size=96` -> `?size=200`.
  static String upgradeGithubAvatarUrl(String url, {int size = 200}) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return trimmed;
    try {
      final uri = Uri.parse(trimmed);
      final host = uri.host.toLowerCase();
      if (host == 'avatars.githubusercontent.com') {
        final params = Map<String, String>.from(uri.queryParameters)
          ..['s'] = '$size';
        return uri.replace(queryParameters: params).toString();
      }
      if (host == 'github.com' && uri.path.toLowerCase().endsWith('.png')) {
        final params = Map<String, String>.from(uri.queryParameters)
          ..['size'] = '$size';
        return uri.replace(queryParameters: params).toString();
      }
    } catch (_) {
      // Malformed URL: leave untouched.
    }
    return trimmed;
  }

  /// Normalizes `github.com/owner/repo/raw/branch/path` to `raw.githubusercontent.com`.
  static String normalizeGitHubRaw(String url) {
    final trimmed = url.trim();
    final rawMatch = RegExp(
      r'^https?://github\.com/([^/]+/[^/]+)/raw/([^/]+)/(.*)$',
    ).firstMatch(trimmed);
    if (rawMatch != null) {
      return 'https://raw.githubusercontent.com/${rawMatch.group(1)}/'
          '${rawMatch.group(2)}/${rawMatch.group(3)}';
    }
    return trimmed;
  }

  /// Expands a repo-relative path such as `images/covers/x.webp` into CDN
  /// mirror URLs (plus the raw GitHub fallback).
  static List<String> localCandidates(String? relativePath) {
    final rel = (relativePath ?? '').trim().replaceFirst(RegExp(r'^/+'), '');
    if (rel.isEmpty) return const [];
    return [
      for (final base in cdnBases) '$base/$rel',
      '$rawDataBase/$rel',
    ];
  }

  /// Routes raster images through wsrv.nl (global CDN + auto WebP + resize),
  /// dramatically reducing payload size (often 4MB -> 40KB) and latency.
  static String? optimizedUrl(
    String? rawUrl, {
    int width = 720,
    int quality = 80,
    bool isAvatar = false,
  }) {
    if (rawUrl == null || rawUrl.trim().isEmpty) return null;
    final normalized = normalizeGitHubRaw(rawUrl);
    if (isUnsupportedOrBadge(normalized)) return null;

    final pathOnly = normalized.toLowerCase().split('?').first;
    // Keep animated GIFs untouched on jsDelivr if possible, otherwise direct.
    if (pathOnly.endsWith('.gif')) {
      return normalized;
    }

    final params = <String, String>{
      'url': normalized,
      'w': width.toString(),
      'output': 'webp',
      'q': quality.toString(),
      if (isAvatar) 'h': width.toString(),
      if (isAvatar) 'fit': 'cover',
    };
    return Uri.https('wsrv.nl', '/', params).toString();
  }

  /// Ordered cover image candidates: local WebP on CDN first, then remote.
  /// Pass [localOnly] for list cards so they never hit the slow remote
  /// fallback (cards without a cached cover show the quote fallback instead).
  static List<String> coverCandidates(
    RepoItem item, {
    int width = 720,
    int quality = 68,
    bool localOnly = false,
  }) {
    final urls = <String>[...localCandidates(item.coverLocal)];
    if (!localOnly) {
      _addRemote(urls, item.coverImage, width: width, quality: quality);
    }
    return urls;
  }

  /// Ordered avatar candidates. New data ships a 200px WebP on the CDN, so it
  /// goes first; legacy 96px cache entries yield to the sharper 200px remote
  /// avatar and stay as an offline fallback.
  static List<String> avatarCandidates(
    RepoItem item, {
    int width = 160,
    int quality = 76,
  }) {
    final local = localCandidates(item.avatarLocal);
    final remote = <String>[];
    _addRemote(
      remote,
      upgradeGithubAvatarUrl(item.authorAvatar, size: width),
      width: width,
      quality: quality,
      isAvatar: true,
    );
    if (item.avatarSize >= 160) {
      return [...local, ...remote];
    }
    return [...remote, ...local];
  }

  /// Ordered gallery slides. Each slide is a list of fallback URLs; locally
  /// cached WebP images come first, followed by any remaining remote gallery
  /// images (e.g. beyond the cache cap) routed through wsrv.nl.
  static List<List<String>> gallerySlides(
    RepoItem item, {
    int width = 1080,
    int quality = 82,
  }) {
    final slides = <List<String>>[];
    final local = item.galleryLocal;
    for (final rel in local) {
      final candidates = localCandidates(rel);
      if (candidates.isNotEmpty) slides.add(candidates);
    }
    final start = local.isNotEmpty ? local.length : 0;
    for (var i = start; i < item.gallery.length; i++) {
      final candidates = <String>[];
      _addRemote(candidates, item.gallery[i], width: width, quality: quality);
      if (candidates.isNotEmpty) slides.add(candidates);
    }
    return slides;
  }

  static void _addRemote(
    List<String> target,
    String? rawUrl, {
    required int width,
    required int quality,
    bool isAvatar = false,
  }) {
    final optimized = optimizedUrl(
      rawUrl,
      width: width,
      quality: quality,
      isAvatar: isAvatar,
    );
    if (optimized != null && !target.contains(optimized)) {
      target.add(optimized);
    }
    if (rawUrl == null) return;
    final raw = normalizeGitHubRaw(rawUrl);
    if (raw.isNotEmpty && !isUnsupportedOrBadge(raw) && !target.contains(raw)) {
      target.add(raw);
    }
  }
}
