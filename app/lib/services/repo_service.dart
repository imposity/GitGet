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
        final url =
            raw['html_url']?.toString() ?? 'https://github.com/$fullName';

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
            period: 'discover',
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
    } catch (_) {
      return const [];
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
