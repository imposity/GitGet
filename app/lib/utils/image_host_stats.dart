/// Lightweight host scoring so failed image mirrors are tried last next time.
class ImageHostStats {
  ImageHostStats._();

  static final Map<String, int> _score = {};

  static String _hostOf(String url) {
    try {
      return Uri.parse(url).host.toLowerCase();
    } catch (_) {
      return '';
    }
  }

  static void recordFailure(String url) {
    final host = _hostOf(url);
    if (host.isEmpty) return;
    _score[host] = (_score[host] ?? 0) - 1;
  }

  static void recordSuccess(String url) {
    final host = _hostOf(url);
    if (host.isEmpty) return;
    final next = (_score[host] ?? 0) + 1;
    _score[host] = next > 4 ? 4 : next;
  }

  /// Stable sort: higher-scored hosts first, original order otherwise.
  static List<String> rank(List<String> urls) {
    if (urls.length < 2 || _score.isEmpty) return urls;
    final indexed = urls.asMap().entries.toList();
    indexed.sort((a, b) {
      final sa = _score[_hostOf(a.value)] ?? 0;
      final sb = _score[_hostOf(b.value)] ?? 0;
      final byScore = sb.compareTo(sa);
      return byScore != 0 ? byScore : a.key.compareTo(b.key);
    });
    return [for (final entry in indexed) entry.value];
  }

  static void reset() => _score.clear();
}
