import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../models/repo_item.dart';

class RepoService {
  static const List<String> remoteBaseUrls = [
    'https://cdn.jsdelivr.net/gh/imposity/GitGet@main/data',
    'https://raw.githubusercontent.com/imposity/GitGet/main/data',
  ];

  final Random _random = Random();
  final List<RepoItem> _trendingPool = [];
  bool _poolLoaded = false;
  int _topicCursor = 0;

  static const Duration _feedCacheTtl = Duration(minutes: 10);
  final Map<String, TrendingFeed> _feedCache = {};
  final Map<String, DateTime> _feedCachedAt = {};
  final Map<String, Future<TrendingFeed>> _feedInFlight = {};
  final Map<String, (DateTime, RepoSearchResult)> _searchCache = {};
  final Map<String, Future<RepoSearchResult>> _searchInFlight = {};

  static const Map<String, List<String>> _categoryQueries = {
    '为你推荐': [
      'stars:>1500 pushed:>2026-01-01',
      'topic:ai stars:>500',
      'topic:developer-tools stars:>500',
      'topic:open-source stars:>800',
      'topic:productivity stars:>300',
      'topic:cli stars:>500',
      'topic:self-hosted stars:>500',
      'topic:automation stars:>400',
    ],
    'AI': [
      'topic:ai stars:>500',
      'topic:llm stars:>300',
      'topic:ai-agent stars:>100',
      'topic:rag stars:>150',
      'topic:mcp stars:>80',
    ],
    'Frontend': [
      'topic:react stars:>1000',
      'topic:vue stars:>600',
      'topic:tailwindcss stars:>400',
      'topic:ui-components stars:>200',
      'topic:nextjs stars:>500',
    ],
    'Mobile': [
      'topic:flutter stars:>400',
      'topic:react-native stars:>400',
      'topic:android stars:>800',
      'topic:swiftui stars:>300',
      'topic:kotlin stars:>500',
    ],
    'Backend': [
      'topic:rust stars:>800',
      'topic:golang stars:>800',
      'topic:database stars:>500',
      'topic:docker stars:>500',
      'topic:api stars:>600',
    ],
    'Tools': [
      'topic:cli stars:>400',
      'topic:developer-tools stars:>500',
      'topic:productivity stars:>300',
      'topic:self-hosted stars:>400',
    ],
    'Game': [
      'topic:game stars:>300',
      'topic:godot stars:>200',
      'topic:game-engine stars:>300',
      'topic:unity stars:>300',
    ],
  };

  static const Map<String, String> _languageColors = {
    'Python': '#3572A5',
    'JavaScript': '#F1E05A',
    'TypeScript': '#3178C6',
    'Dart': '#00B4AB',
    'Rust': '#DEA584',
    'Go': '#00ADD8',
    'Java': '#B07219',
    'Kotlin': '#A97BFF',
    'Swift': '#F05138',
    'C++': '#F34B7D',
    'C': '#555555',
    'C#': '#178600',
    'Vue': '#41B883',
    'Shell': '#89E051',
    'HTML': '#E34C26',
    'CSS': '#563D7C',
  };

  Future<TrendingFeed> fetchTrending({
    String period = 'daily',
    bool forceRefresh = false,
  }) async {
    final cached = _feedCache[period];
    final cachedAt = _feedCachedAt[period];
    if (!forceRefresh &&
        cached != null &&
        cachedAt != null &&
        DateTime.now().difference(cachedAt) < _feedCacheTtl) {
      return cached;
    }

    // Deduplicate concurrent requests (Discover pool + Ranking tab both ask
    // for daily/weekly/monthly right after launch).
    final inFlight = _feedInFlight[period];
    if (inFlight != null) return inFlight;

    final future = _fetchTrendingRemote(period);
    _feedInFlight[period] = future;
    try {
      final feed = await future;
      if (!feed.isOfflineFallback) {
        _feedCache[period] = feed;
        _feedCachedAt[period] = DateTime.now();
      }
      return feed;
    } finally {
      _feedInFlight.remove(period);
    }
  }

  Future<TrendingFeed> _fetchTrendingRemote(String period) async {
    for (final base in remoteBaseUrls) {
      try {
        final uri = Uri.parse('$base/$period.json');
        final response = await http.get(uri).timeout(
              const Duration(seconds: 6),
            );
        if (response.statusCode == 200) {
          final map = json.decode(utf8.decode(response.bodyBytes))
              as Map<String, dynamic>;
          return _parseFeed(map, period: period, isOfflineFallback: false);
        }
      } catch (_) {
        // Try next mirror or bundled offline asset
      }
    }

    final rawAsset = await rootBundle.loadString('assets/data/daily.json');
    final map = json.decode(rawAsset) as Map<String, dynamic>;
    return _parseFeed(map, period: period, isOfflineFallback: true);
  }

  /// Loads and caches daily + weekly + monthly trending repos into a single pool.
  Future<void> _ensureTrendingPool() async {
    if (_poolLoaded && _trendingPool.isNotEmpty) return;
    final seen = <String>{};
    final collected = <RepoItem>[];

    final results = await Future.wait([
      fetchTrending(period: 'daily'),
      fetchTrending(period: 'weekly'),
      fetchTrending(period: 'monthly'),
    ]);

    for (final feed in results) {
      for (final item in feed.items) {
        if (seen.add(item.id)) {
          collected.add(item);
        }
      }
    }

    _trendingPool
      ..clear()
      ..addAll(collected);
    _poolLoaded = true;
  }

  /// Fetches a fresh batch of repositories for infinite scrolling or pull-to-refresh.
  /// Always avoids duplicating [excludeIds] whenever new items are available.
  Future<List<RepoItem>> fetchDiscoverBatch({
    required String category,
    required Set<String> excludeIds,
    bool isRefresh = false,
    int pageSize = 15,
  }) async {
    await _ensureTrendingPool();
    final batch = <RepoItem>[];
    final batchIds = <String>{};

    // 1. On refresh, pick a fresh shuffled slice from GitHub Search API first
    //    so every pull-to-refresh brings noticeably different content.
    if (isRefresh) {
      final remote = await _fetchFromGitHubSearch(
        category: category,
        excludeIds: excludeIds,
        perPage: pageSize,
      );
      for (final item in remote) {
        if (batchIds.add(item.id)) {
          batch.add(item);
        }
      }
    }

    // 2. Mix in unseen items from the curated trending pool (which have README covers).
    final poolCandidates = _trendingPool.where((item) {
      final matchesCat = category == '为你推荐' || item.category == category;
      return matchesCat &&
          !excludeIds.contains(item.id) &&
          !batchIds.contains(item.id);
    }).toList()
      ..shuffle(_random);

    for (final item in poolCandidates) {
      if (batch.length >= pageSize) break;
      if (batchIds.add(item.id)) {
        batch.add(item);
      }
    }

    // 3. If we still need more items (infinite scroll!), query GitHub Search API.
    if (batch.length < pageSize) {
      final remote = await _fetchFromGitHubSearch(
        category: category,
        excludeIds: {...excludeIds, ...batchIds},
        perPage: pageSize - batch.length + 5,
      );
      for (final item in remote) {
        if (batch.length >= pageSize) break;
        if (batchIds.add(item.id)) {
          batch.add(item);
        }
      }
    }

    // 4. Offline/rate-limit safety net: recycle a shuffled slice of trending pool
    //    so the user never hits a dead end even without internet.
    if (batch.isEmpty && _trendingPool.isNotEmpty) {
      final recycled = _trendingPool.where((item) {
        return category == '为你推荐' || item.category == category;
      }).toList();
      final source = recycled.isNotEmpty ? recycled : List.of(_trendingPool);
      source.shuffle(_random);
      batch.addAll(source.take(pageSize));
    }

    if (isRefresh) {
      batch.shuffle(_random);
    }
    return batch;
  }

  Future<List<RepoItem>> _fetchFromGitHubSearch({
    required String category,
    required Set<String> excludeIds,
    int perPage = 15,
  }) async {
    final queries = _categoryQueries[category] ?? _categoryQueries['为你推荐']!;
    final query = queries[_topicCursor % queries.length];
    _topicCursor++;
    // Pick a varied page (1..10) so repeated refreshes & scrolls surface new repos.
    final page = 1 + _random.nextInt(10);

    try {
      final uri = Uri.https(
        'api.github.com',
        '/search/repositories',
        {
          'q': query,
          'sort': _random.nextBool() ? 'stars' : 'updated',
          'order': 'desc',
          'per_page': perPage.clamp(5, 30).toString(),
          'page': page.toString(),
        },
      );
      final resp = await http.get(
        uri,
        headers: const {'Accept': 'application/vnd.github+json'},
      ).timeout(const Duration(seconds: 8));

      if (resp.statusCode != 200) return const [];
      final decoded =
          json.decode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      final rawItems = decoded['items'] as List<dynamic>? ?? const [];
      return _parseSearchItems(
        rawItems,
        category: category,
        excludeIds: excludeIds,
      );
    } catch (_) {
      return const [];
    }
  }

  /// Parses repository objects returned by the GitHub Search API into
  /// [RepoItem]s. Used by both infinite-scroll discovery and keyword search.
  List<RepoItem> _parseSearchItems(
    List<dynamic> rawItems, {
    required String category,
    Set<String> excludeIds = const {},
  }) {
    final results = <RepoItem>[];
    for (final raw in rawItems) {
      if (raw is! Map<String, dynamic>) continue;
      final fullName = raw['full_name']?.toString() ?? '';
      if (fullName.isEmpty || excludeIds.contains(fullName)) continue;

      final ownerMap = raw['owner'] as Map<String, dynamic>?;
      final owner = ownerMap?['login']?.toString() ??
          (fullName.contains('/') ? fullName.split('/').first : '');
      final avatar = ownerMap?['avatar_url']?.toString() ??
          'https://github.com/$owner.png?size=96';
      final language = raw['language']?.toString() ?? 'Unknown';
      final description = raw['description']?.toString() ?? 'GitHub 热门开源项目';
      final stars = (raw['stargazers_count'] as num?)?.toInt() ?? 0;
      final forks = (raw['forks_count'] as num?)?.toInt() ?? 0;
      final url = raw['html_url']?.toString() ?? 'https://github.com/$fullName';

      results.add(
        RepoItem(
          rank: 0,
          id: fullName,
          fullName: fullName,
          owner: owner,
          name: raw['name']?.toString() ?? fullName,
          url: url,
          description: description,
          language: language,
          languageColor: _languageColors[language] ?? '#6366F1',
          stars: stars,
          forks: forks,
          starsPeriod: 0,
          period: 'search',
          category: category == '为你推荐'
              ? _inferCategory(language, description, fullName)
              : category,
          authorAvatar: avatar,
          coverImage: null,
          gallery: const [],
          readmeExcerpt: '',
        ),
      );
    }
    return results;
  }

  /// GitHub-style repository search: returns the top [limit] (default 20)
  /// repositories ordered by stars. When the network or rate limit blocks the
  /// API, falls back to matching the bundled trending pool locally.
  Future<RepoSearchResult> searchRepositories(
    String query, {
    int limit = 20,
    bool forceRefresh = false,
  }) async {
    final q = query.trim();
    if (q.isEmpty) {
      return const RepoSearchResult(items: [], totalCount: 0);
    }

    final cacheKey = '$q::$limit';
    final cached = _searchCache[cacheKey];
    if (!forceRefresh &&
        cached != null &&
        DateTime.now().difference(cached.$1) < _feedCacheTtl) {
      return cached.$2;
    }

    final inFlight = _searchInFlight[cacheKey];
    if (inFlight != null && !forceRefresh) return inFlight;

    final future = _searchRemote(q, limit);
    _searchInFlight[cacheKey] = future;
    try {
      final result = await future;
      if (!result.fromLocalFallback) {
        _searchCache[cacheKey] = (DateTime.now(), result);
      }
      return result;
    } finally {
      _searchInFlight.remove(cacheKey);
    }
  }

  Future<RepoSearchResult> _searchRemote(String query, int limit) async {
    try {
      final uri = Uri.https(
        'api.github.com',
        '/search/repositories',
        {
          'q': query,
          'sort': 'stars',
          'order': 'desc',
          'per_page': limit.clamp(1, 30).toString(),
        },
      );
      final resp = await http.get(
        uri,
        headers: const {
          'Accept': 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
        },
      ).timeout(const Duration(seconds: 8));

      if (resp.statusCode == 200) {
        final decoded =
            json.decode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
        final total = (decoded['total_count'] as num?)?.toInt() ?? 0;
        final rawItems = decoded['items'] as List<dynamic>? ?? const [];
        final items = _parseSearchItems(rawItems, category: '为你推荐');
        return RepoSearchResult(items: items, totalCount: total);
      }

      String? apiMessage;
      try {
        final body = json.decode(utf8.decode(resp.bodyBytes));
        if (body is Map<String, dynamic>) {
          apiMessage = body['message']?.toString();
        }
      } catch (_) {
        // Ignore malformed error body.
      }

      final local = await _searchLocalPool(query, limit: limit);
      final rateLimited = resp.statusCode == 403 || resp.statusCode == 429;
      return RepoSearchResult(
        items: local,
        totalCount: local.length,
        fromLocalFallback: true,
        notice: rateLimited
            ? 'GitHub 搜索暂时被限流，已显示本地匹配结果'
            : (apiMessage != null && apiMessage.isNotEmpty
                ? 'GitHub 搜索失败：$apiMessage'
                : 'GitHub 搜索失败（${resp.statusCode}），已显示本地匹配结果'),
      );
    } catch (_) {
      final local = await _searchLocalPool(query, limit: limit);
      return RepoSearchResult(
        items: local,
        totalCount: local.length,
        fromLocalFallback: true,
        notice: '网络不可用，已显示本地匹配结果',
      );
    }
  }

  /// Offline fallback: matches plain keywords and common GitHub qualifiers
  /// (`language:`, `stars:>`, `user:`, `org:`) against the trending pool.
  Future<List<RepoItem>> _searchLocalPool(
    String query, {
    int limit = 20,
  }) async {
    await _ensureTrendingPool();
    final tokens = query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    if (tokens.isEmpty) return const [];

    final matches = _trendingPool.where((item) {
      for (final token in tokens) {
        if (token.contains(':')) {
          if (!_matchesQualifier(item, token)) return false;
          continue;
        }
        final keyword = token.replaceAll('"', '');
        if (keyword.isEmpty) continue;
        final haystack = [
          item.fullName,
          item.description,
          item.descriptionZh ?? '',
          item.language,
          item.category,
        ].join(' ').toLowerCase();
        if (!haystack.contains(keyword)) return false;
      }
      return true;
    }).toList()
      ..sort((a, b) => b.stars.compareTo(a.stars));
    return matches.take(limit).toList();
  }

  bool _matchesQualifier(RepoItem item, String token) {
    final separator = token.indexOf(':');
    if (separator <= 0) return true;
    final key = token.substring(0, separator);
    final value = token.substring(separator + 1).trim();
    if (value.isEmpty) return true;

    switch (key) {
      case 'language':
        return item.language.toLowerCase() == value;
      case 'user':
      case 'org':
        return item.owner.toLowerCase() == value;
      case 'topic':
        final haystack =
            '${item.description} ${item.descriptionZh ?? ''}'.toLowerCase();
        return haystack.contains(value);
      case 'stars':
        final match = RegExp(r'^(>=|<=|>|<)?(\d+)$').firstMatch(value);
        if (match == null) return true;
        final target = int.parse(match.group(2)!);
        final stars = item.stars;
        switch (match.group(1)) {
          case '>':
            return stars > target;
          case '>=':
            return stars >= target;
          case '<':
            return stars < target;
          case '<=':
            return stars <= target;
          default:
            return stars == target;
        }
      default:
        // Unknown qualifier: ignore locally.
        return true;
    }
  }

  String _inferCategory(String language, String description, String fullName) {
    final text = '$language $description $fullName'.toLowerCase();
    if (text.contains('ai') ||
        text.contains('llm') ||
        text.contains('gpt') ||
        text.contains('agent') ||
        text.contains('model')) {
      return 'AI';
    }
    if (text.contains('flutter') ||
        text.contains('android') ||
        text.contains('ios') ||
        text.contains('swift') ||
        text.contains('kotlin')) {
      return 'Mobile';
    }
    if (text.contains('react') ||
        text.contains('vue') ||
        text.contains('next') ||
        text.contains('css') ||
        text.contains('typescript')) {
      return 'Frontend';
    }
    if (text.contains('rust') ||
        text.contains('golang') ||
        text.contains('docker') ||
        text.contains('database') ||
        text.contains('server')) {
      return 'Backend';
    }
    if (text.contains('game') ||
        text.contains('godot') ||
        text.contains('3d')) {
      return 'Game';
    }
    return 'Tools';
  }

  TrendingFeed _parseFeed(
    Map<String, dynamic> map, {
    required String period,
    required bool isOfflineFallback,
  }) {
    final rawItems = (map['items'] as List<dynamic>? ?? const []);
    final items = rawItems
        .map((e) => RepoItem.fromJson(e as Map<String, dynamic>))
        .toList();
    return TrendingFeed(
      period: map['period']?.toString() ?? period,
      updatedAt: map['updated_at']?.toString() ?? '',
      items: items,
      isOfflineFallback: isOfflineFallback,
    );
  }
}

/// Result of a GitHub-style repository search.
class RepoSearchResult {
  final List<RepoItem> items;

  /// Total number of repositories matching the query on GitHub (may be much
  /// larger than [items.length]).
  final int totalCount;

  /// True when the API was unreachable / rate limited and [items] came from
  /// the bundled trending pool instead.
  final bool fromLocalFallback;

  /// Optional user-facing hint when the remote search could not be used.
  final String? notice;

  const RepoSearchResult({
    required this.items,
    required this.totalCount,
    this.fromLocalFallback = false,
    this.notice,
  });
}
