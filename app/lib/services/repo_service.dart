import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/repo_item.dart';

class RepoService {
  /// Data lives on the orphan `data` branch (force-pushed daily, single
  /// commit) so images/JSON never bloat the main repository history.
  static const List<String> remoteBaseUrls = [
    'https://cdn.jsdelivr.net/gh/imposity/GitGet@data/data',
    'https://fastly.jsdelivr.net/gh/imposity/GitGet@data/data',
    'https://raw.githubusercontent.com/imposity/GitGet/data/data',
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
  final Map<String, (DateTime, RepoDetails)> _repoDetailsCache = {};
  final Map<String, String> _repoReadmeCache = {};
  List<String>? _hotKeywords;
  DateTime? _hotKeywordsAt;
  final Map<String, ReadmeExcerpt> _readmeCache = {};
  Map<String, dynamic>? _meta;
  DateTime? _metaAt;
  static const String _topStarsCacheKey = 'gitget_top_stars_cache_v1';
  static const Duration _topStarsTtl = Duration(minutes: 30);
  List<RepoItem>? _topStars;
  DateTime? _topStarsAt;
  Future<List<RepoItem>>? _topStarsInFlight;

  static const List<String> defaultHotKeywords = [
    'flutter',
    'AI agent',
    'rust',
    'cli',
    'self-hosted',
    'llm',
    'docker',
    'react',
  ];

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
    ],
    'MCP': [
      'topic:mcp stars:>100',
      'topic:mcp-server stars:>50',
      'topic:model-context-protocol stars:>30',
      'mcp in:name,description stars:>300',
    ],
    'Skill': [
      'topic:claude-skills stars:>30',
      'topic:agent-skills stars:>30',
      'topic:claude-skill stars:>30',
      'claude skill in:name,description stars:>100',
      'skill in:name stars:>100',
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
          final body = utf8.decode(response.bodyBytes);
          final map = json.decode(body) as Map<String, dynamic>;
          await _saveFeedToDisk(period, body);
          return _parseFeed(map, period: period, isOfflineFallback: false);
        }
      } catch (_) {
        // Try next mirror, then disk cache, then bundled offline asset
      }
    }

    final cachedRaw = await _loadFeedFromDisk(period);
    if (cachedRaw != null) {
      try {
        final map = json.decode(cachedRaw) as Map<String, dynamic>;
        return _parseFeed(map, period: period, isOfflineFallback: true);
      } catch (_) {
        // Corrupted cache: fall through to bundled asset
      }
    }

    final rawAsset = await rootBundle.loadString('assets/data/daily.json');
    final map = json.decode(rawAsset) as Map<String, dynamic>;
    return _parseFeed(map, period: period, isOfflineFallback: true);
  }

  Future<void> _saveFeedToDisk(String period, String body) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('gitget_feed_cache_$period', body);
    } catch (_) {
      // Ignore cache write failures
    }
  }

  Future<String?> _loadFeedFromDisk(String period) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString('gitget_feed_cache_$period');
    } catch (_) {
      return null;
    }
  }

  /// Fetches `meta.json` (update time, counts, hot keywords).
  Future<Map<String, dynamic>?> fetchMeta({bool forceRefresh = false}) async {
    final cached = _meta;
    final cachedAt = _metaAt;
    if (!forceRefresh &&
        cached != null &&
        cachedAt != null &&
        DateTime.now().difference(cachedAt) < _feedCacheTtl) {
      return cached;
    }
    for (final base in remoteBaseUrls) {
      try {
        final resp = await http
            .get(Uri.parse('$base/meta.json'))
            .timeout(const Duration(seconds: 5));
        if (resp.statusCode == 200) {
          final map =
              json.decode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
          _meta = map;
          _metaAt = DateTime.now();
          return map;
        }
      } catch (_) {
        // Try next mirror
      }
    }
    return _meta;
  }

  /// Hot search keywords published by the scraper in `meta.json`.
  Future<List<String>> fetchHotKeywords() async {
    final cached = _hotKeywords;
    final cachedAt = _hotKeywordsAt;
    if (cached != null &&
        cachedAt != null &&
        DateTime.now().difference(cachedAt) < _feedCacheTtl) {
      return cached;
    }
    final meta = await fetchMeta();
    final list = (meta?['hot_keywords'] as List<dynamic>? ?? const [])
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (list.isNotEmpty) {
      _hotKeywords = list;
      _hotKeywordsAt = DateTime.now();
      return list;
    }
    return defaultHotKeywords;
  }

  /// Clears in-memory caches and the on-disk feed cache.
  Future<void> clearLocalCaches() async {
    _feedCache.clear();
    _feedCachedAt.clear();
    _searchCache.clear();
    _repoDetailsCache.clear();
    _repoReadmeCache.clear();
    _hotKeywords = null;
    _hotKeywordsAt = null;
    _meta = null;
    _topStars = null;
    _topStarsAt = null;
    _readmeCache.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_topStarsCacheKey);
      final readmeKeys =
          prefs.getKeys().where((k) => k.startsWith('gitget_readme_')).toList();
      for (final key in readmeKeys) {
        await prefs.remove(key);
      }
    } catch (_) {
      // Ignore cache cleanup failures
    }
    _metaAt = null;
    _poolLoaded = false;
    _trendingPool.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final period in const ['daily', 'weekly', 'monthly']) {
        await prefs.remove('gitget_feed_cache_$period');
      }
    } catch (_) {
      // Ignore cache clear failures
    }
  }

  /// Fetches repository metadata (license, last push, issues, topics) from
  /// the GitHub API. Used by the detail page; failures are silent.
  Future<RepoDetails?> fetchRepoDetails(String fullName) async {
    final cached = _repoDetailsCache[fullName];
    if (cached != null &&
        DateTime.now().difference(cached.$1) < _feedCacheTtl) {
      return cached.$2;
    }
    try {
      final uri = Uri.https('api.github.com', '/repos/$fullName');
      final resp = await http.get(
        uri,
        headers: const {
          'Accept': 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
        },
      ).timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) return null;
      final map =
          json.decode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;

      String? license;
      final licenseMap = map['license'];
      if (licenseMap is Map<String, dynamic>) {
        license =
            licenseMap['spdx_id']?.toString() ?? licenseMap['name']?.toString();
        if (license == null || license.isEmpty || license == 'NOASSERTION') {
          license = licenseMap['name']?.toString();
        }
      }
      final topics = (map['topics'] as List<dynamic>? ?? const [])
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
      final homepage = map['homepage']?.toString().trim();

      final details = RepoDetails(
        license: (license == null || license.isEmpty || license == 'null')
            ? null
            : license,
        pushedAt: map['pushed_at']?.toString(),
        openIssues: (map['open_issues_count'] as num?)?.toInt(),
        topics: topics,
        homepage: (homepage == null || homepage.isEmpty) ? null : homepage,
        archived: map['archived'] == true,
      );
      _repoDetailsCache[fullName] = (DateTime.now(), details);
      return details;
    } catch (_) {
      return null;
    }
  }

  /// Fetches the full README Markdown for a repo (e.g. GitHub search results
  /// that did not ship a pre-baked `readme_excerpt`).
  Future<String?> fetchRepoReadme(
    String fullName, {
    int maxChars = 12000,
  }) async {
    final cached = _repoReadmeCache[fullName];
    if (cached != null) return cached;
    try {
      final uri = Uri.https('api.github.com', '/repos/$fullName/readme');
      final resp = await http.get(
        uri,
        headers: const {
          'Accept': 'application/vnd.github.raw',
          'X-GitHub-Api-Version': '2022-11-28',
        },
      ).timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) return null;
      var text = utf8.decode(resp.bodyBytes).trim();
      if (text.isEmpty) return null;
      if (text.length > maxChars) {
        text = '${text.substring(0, maxChars)}\n\n…';
      }
      _repoReadmeCache[fullName] = text;
      return text;
    } catch (_) {
      return null;
    }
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
    // Skill / MCP are niche topics: surface the most-starred repos from the
    // first pages instead of a random deep page full of tiny projects.
    final curated = category == 'Skill' || category == 'MCP';
    // Pick a varied page (1..10) so repeated refreshes & scrolls surface new repos.
    final page = curated ? 1 + _random.nextInt(2) : 1 + _random.nextInt(10);

    try {
      final uri = Uri.https(
        'api.github.com',
        '/search/repositories',
        {
          'q': query,
          'sort':
              curated ? 'stars' : (_random.nextBool() ? 'stars' : 'updated'),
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
      final parsed = _parseSearchItems(
        rawItems,
        category: category,
        excludeIds: excludeIds,
      );
      if (parsed.isEmpty && page > 1) {
        // Narrow topics (e.g. Skill / MCP) may not have 10 pages of results;
        // fall back to the first page before giving up.
        final firstUri = Uri.https(
          'api.github.com',
          '/search/repositories',
          {
            'q': query,
            'sort': 'stars',
            'order': 'desc',
            'per_page': perPage.clamp(5, 30).toString(),
            'page': '1',
          },
        );
        final firstResp = await http.get(
          firstUri,
          headers: const {'Accept': 'application/vnd.github+json'},
        ).timeout(const Duration(seconds: 8));
        if (firstResp.statusCode == 200) {
          final firstDecoded = json.decode(
            utf8.decode(firstResp.bodyBytes),
          ) as Map<String, dynamic>;
          final firstItems =
              firstDecoded['items'] as List<dynamic>? ?? const [];
          return _parseSearchItems(
            firstItems,
            category: category,
            excludeIds: excludeIds,
          );
        }
      }
      return parsed;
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
    int startRank = 0,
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
          rank: startRank > 0 ? startRank + results.length : 0,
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
    int page = 1,
    bool forceRefresh = false,
  }) async {
    final q = query.trim();
    if (q.isEmpty) {
      return const RepoSearchResult(items: [], totalCount: 0);
    }

    final cacheKey = '$q::$limit::$page';
    final cached = _searchCache[cacheKey];
    if (!forceRefresh &&
        cached != null &&
        DateTime.now().difference(cached.$1) < _feedCacheTtl) {
      return cached.$2;
    }

    final inFlight = _searchInFlight[cacheKey];
    if (inFlight != null && !forceRefresh) return inFlight;

    final future = _searchRemote(q, limit, page);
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

  Future<RepoSearchResult> _searchRemote(
    String query,
    int limit,
    int page,
  ) async {
    try {
      final uri = Uri.https(
        'api.github.com',
        '/search/repositories',
        {
          'q': query,
          'sort': 'stars',
          'order': 'desc',
          'per_page': limit.clamp(1, 50).toString(),
          'page': page.clamp(1, 100).toString(),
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
        return RepoSearchResult(items: items, totalCount: total, page: page);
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
        page: page,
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
        page: page,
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
    if (RegExp(r'\bmcp\b').hasMatch(text) ||
        text.contains('model context protocol') ||
        text.contains('model-context-protocol')) {
      return 'MCP';
    }
    if (RegExp(r'\bskills?\b').hasMatch(text)) {
      return 'Skill';
    }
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

  /// Stable per-repo filename for the on-demand README JSON (mirrors the
  /// scraper's `readme_key`).
  static String readmeKey(String fullName) {
    return fullName
        .trim()
        .replaceAll('/', '__')
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  }

  /// README excerpt for a repo. New feed JSON omits README text (~80% of the
  /// payload); it is fetched from `data/readmes/<key>.json` on demand and
  /// cached locally. Legacy data with an inline excerpt returns immediately.
  Future<ReadmeExcerpt?> fetchReadmeExcerpt(
    RepoItem item, {
    bool forceRefresh = false,
  }) async {
    final inline = item.readmeExcerpt.trim();
    final inlineZh = item.readmeZh?.trim();
    if (inline.isNotEmpty || (inlineZh != null && inlineZh.isNotEmpty)) {
      return ReadmeExcerpt(excerpt: inline, zh: item.readmeZh);
    }
    final key = readmeKey(item.fullName);
    final cached = _readmeCache[key];
    if (!forceRefresh && cached != null) return cached;

    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {}
    final prefsKey = 'gitget_readme_$key';
    if (!forceRefresh) {
      final raw = prefs?.getString(prefsKey);
      if (raw != null && raw.isNotEmpty) {
        try {
          final map = json.decode(raw) as Map<String, dynamic>;
          final result = ReadmeExcerpt(
            excerpt: map['readme_excerpt']?.toString() ?? '',
            zh: map['readme_zh']?.toString(),
          );
          _readmeCache[key] = result;
          return result;
        } catch (_) {
          // Corrupted cache: refetch below.
        }
      }
    }

    for (final base in remoteBaseUrls) {
      try {
        final resp = await http
            .get(Uri.parse('$base/readmes/$key.json'))
            .timeout(const Duration(seconds: 6));
        if (resp.statusCode == 200) {
          final map =
              json.decode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
          final result = ReadmeExcerpt(
            excerpt: map['readme_excerpt']?.toString() ?? '',
            zh: map['readme_zh']?.toString(),
          );
          _readmeCache[key] = result;
          try {
            await prefs?.setString(
              prefsKey,
              json.encode({
                'readme_excerpt': result.excerpt,
                'readme_zh': result.zh,
              }),
            );
          } catch (_) {}
          return result;
        }
      } catch (_) {
        // Try the next mirror.
      }
    }
    return null;
  }

  /// Top 100 GitHub repositories ordered by total stars (descending).
  ///
  /// Uses the GitHub Search API (`stars:>10000`, sort=stars) with a 30 minute
  /// memory cache and an on-disk copy so the ranking still opens offline.
  Future<List<RepoItem>> fetchTopStarred({bool forceRefresh = false}) async {
    final cached = _topStars;
    final cachedAt = _topStarsAt;
    if (!forceRefresh &&
        cached != null &&
        cachedAt != null &&
        DateTime.now().difference(cachedAt) < _topStarsTtl) {
      return cached;
    }
    final inFlight = _topStarsInFlight;
    if (inFlight != null && !forceRefresh) return inFlight;

    final future = _fetchTopStarredRemote();
    _topStarsInFlight = future;
    try {
      final items = await future;
      if (items.isNotEmpty) {
        _topStars = items;
        _topStarsAt = DateTime.now();
        await _saveTopStarsToDisk(items);
        return items;
      }
      final disk = await _loadTopStarsFromDisk();
      if (disk.isNotEmpty) {
        _topStars = disk;
        _topStarsAt = DateTime.now();
        return disk;
      }
      return _topStars ?? const [];
    } finally {
      _topStarsInFlight = null;
    }
  }

  Future<List<RepoItem>> _fetchTopStarredRemote() async {
    try {
      final uri = Uri.https('api.github.com', '/search/repositories', {
        'q': 'stars:>10000',
        'sort': 'stars',
        'order': 'desc',
        'per_page': '100',
        'page': '1',
      });
      final resp = await http.get(
        uri,
        headers: const {
          'Accept': 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
        },
      ).timeout(const Duration(seconds: 12));
      if (resp.statusCode != 200) return const [];
      final decoded =
          json.decode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      final rawItems = decoded['items'] as List<dynamic>? ?? const [];
      final items = _parseSearchItems(
        rawItems,
        category: '为你推荐',
        startRank: 1,
      );
      items.sort((a, b) => b.stars.compareTo(a.stars));
      return items.take(100).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveTopStarsToDisk(List<RepoItem> items) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = json.encode({
        'updated_at': DateTime.now().toIso8601String(),
        'items': items.map((e) => e.toJson()).toList(),
      });
      await prefs.setString(_topStarsCacheKey, payload);
    } catch (_) {
      // Ignore cache write failures
    }
  }

  Future<List<RepoItem>> _loadTopStarsFromDisk() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_topStarsCacheKey);
      if (raw == null || raw.isEmpty) return const [];
      final map = json.decode(raw) as Map<String, dynamic>;
      final list = map['items'] as List<dynamic>? ?? const [];
      return list
          .map((e) => RepoItem.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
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

/// README excerpt + pre-baked Chinese translation for one repository.
class ReadmeExcerpt {
  final String excerpt;
  final String? zh;

  const ReadmeExcerpt({required this.excerpt, this.zh});
}

/// Result of a GitHub-style repository search.
class RepoSearchResult {
  final List<RepoItem> items;

  /// Total number of repositories matching the query on GitHub (may be much
  /// larger than [items.length]).
  final int totalCount;

  /// 1-based page number of this result.
  final int page;

  /// True when the API was unreachable / rate limited and [items] came from
  /// the bundled trending pool instead.
  final bool fromLocalFallback;

  /// Optional user-facing hint when the remote search could not be used.
  final String? notice;

  const RepoSearchResult({
    required this.items,
    required this.totalCount,
    this.page = 1,
    this.fromLocalFallback = false,
    this.notice,
  });

  bool get hasMore => items.isNotEmpty && page * items.length < totalCount;
}

/// Lightweight repository metadata fetched from the GitHub API.
class RepoDetails {
  final String? license;
  final String? pushedAt;
  final int? openIssues;
  final List<String> topics;
  final String? homepage;
  final bool archived;

  const RepoDetails({
    this.license,
    this.pushedAt,
    this.openIssues,
    this.topics = const [],
    this.homepage,
    this.archived = false,
  });
}
