import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/repo_item.dart';
import '../services/bookmark_service.dart';
import '../services/repo_service.dart';
import '../services/settings_service.dart';
import '../services/translation_service.dart';
import '../theme/x_theme.dart';
import '../utils/image_prefetcher.dart';
import '../utils/image_url_helper.dart';
import '../widgets/large_title_bar.dart';
import '../widgets/repo_card.dart';
import '../widgets/skeleton.dart';
import 'detail_page.dart';

class DiscoverPage extends StatefulWidget {
  final RepoService repoService;
  final BookmarkService bookmarkService;
  final TranslationService translationService;
  final SettingsService settingsService;

  /// Reports whether the page is currently in search mode (search field
  /// focused or search results / filters active) so the host can hide the
  /// bottom navigation bar and restore it once search ends.
  final ValueChanged<bool>? onSearchStateChanged;

  const DiscoverPage({
    super.key,
    required this.repoService,
    required this.bookmarkService,
    required this.translationService,
    required this.settingsService,
    this.onSearchStateChanged,
  });

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
  static const List<String> _categories = [
    '为你推荐',
    'AI',
    'MCP',
    'Skill',
    'Frontend',
    'Mobile',
    'Backend',
    'Tools',
    'Game',
  ];

  static const List<String> _filterLanguages = [
    'Python',
    'TypeScript',
    'JavaScript',
    'Rust',
    'Go',
    'Dart',
    'C++',
    'Java',
    'Kotlin',
    'Swift',
    'C#',
  ];

  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final List<RepoItem> _items = [];
  final Set<String> _seenOnCurrentSession = {};
  final Set<String> _lastRefreshIds = {};

  String _selectedCategory = '为你推荐';
  String _searchQuery = '';
  bool _loading = true;
  bool _loadingMore = false;
  bool _searchFocused = false;

  Timer? _searchDebounce;
  int _searchSeq = 0;
  List<RepoItem>? _searchResults;
  int _searchTotal = 0;
  int _searchPage = 1;
  bool _searchHasMore = false;
  bool _searchLoading = false;
  bool _searchLoadingMore = false;
  bool _searchFromLocal = false;
  String? _searchNotice;

  String? _filterLanguage;
  int? _filterStars;
  int? _filterDays;
  List<String> _hotKeywords = RepoService.defaultHotKeywords;
  bool? _reportedSearchActive;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _searchFocus.addListener(_onSearchFocusChanged);
    _loadInitial(isRefresh: false);
    _loadHotKeywords();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchFocus.removeListener(_onSearchFocusChanged);
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onSearchFocusChanged() {
    if (!mounted) return;
    if (_searchFocused != _searchFocus.hasFocus) {
      setState(() => _searchFocused = _searchFocus.hasFocus);
    }
  }

  /// Notifies the host after the frame whenever search mode toggles.
  void _reportSearchState(bool active) {
    if (_reportedSearchActive == active) return;
    _reportedSearchActive = active;
    final callback = widget.onSearchStateChanged;
    if (callback == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      callback(active);
    });
  }

  Future<void> _loadHotKeywords() async {
    final keywords = await widget.repoService.fetchHotKeywords();
    if (!mounted) return;
    setState(() => _hotKeywords = keywords);
  }

  bool get _hasActiveFilters =>
      _filterLanguage != null || _filterStars != null || _filterDays != null;

  bool get _searching => _searchQuery.trim().isNotEmpty || _hasActiveFilters;

  /// Builds the final GitHub query by appending active filter qualifiers.
  String _effectiveQuery(String raw) {
    final parts = <String>[];
    final base = raw.trim();
    if (base.isNotEmpty) parts.add(base);
    if (_filterLanguage != null) {
      parts.add('language:${_filterLanguage!}');
    }
    if (_filterStars != null) {
      parts.add('stars:>=${_filterStars!}');
    }
    if (_filterDays != null) {
      final d = DateTime.now().subtract(Duration(days: _filterDays!));
      final date = '${d.year.toString().padLeft(4, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';
      parts.add('pushed:>=$date');
    }
    return parts.join(' ');
  }

  void _resetSearchState() {
    _searchSeq++;
    _searchLoading = false;
    _searchLoadingMore = false;
    _searchResults = null;
    _searchTotal = 0;
    _searchPage = 1;
    _searchHasMore = false;
    _searchFromLocal = false;
    _searchNotice = null;
  }

  void _onSearchChanged(String value) {
    final query = value.trim();
    _searchDebounce?.cancel();
    setState(() {
      _searchQuery = value;
      if (query.isEmpty && !_hasActiveFilters) {
        _resetSearchState();
      } else {
        _searchSeq++;
        _searchLoading = true;
        _searchNotice = null;
        _searchResults = null;
        _searchTotal = 0;
        _searchHasMore = false;
        _searchPage = 1;
      }
    });
    if (query.isEmpty && !_hasActiveFilters) return;
    _searchDebounce = Timer(const Duration(milliseconds: 450), () {
      _runSearch(_searchQuery);
    });
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _filterLanguage = null;
      _filterStars = null;
      _filterDays = null;
      _resetSearchState();
    });
  }

  /// Leaves search mode completely: hides the keyboard, clears the query and
  /// filters, and returns to the discover feed (restoring the tab bar).
  void _exitSearch() {
    _searchDebounce?.cancel();
    _searchFocus.unfocus();
    if (_searchQuery.trim().isEmpty && !_hasActiveFilters) return;
    _clearSearch();
  }

  void _submitSuggestion(String query) {
    _searchDebounce?.cancel();
    _searchController.text = query;
    _searchController.selection = TextSelection.collapsed(offset: query.length);
    _searchFocus.unfocus();
    setState(() {
      _searchQuery = query;
      _searchLoading = true;
      _searchNotice = null;
      _searchResults = null;
      _searchTotal = 0;
      _searchHasMore = false;
      _searchPage = 1;
    });
    _runSearch(query);
  }

  Future<void> _runSearch(String rawQuery, {bool forceRefresh = false}) async {
    final query = _effectiveQuery(rawQuery);
    if (query.isEmpty) return;
    final seq = ++_searchSeq;
    setState(() {
      _searchLoading = true;
      _searchLoadingMore = false;
      _searchNotice = null;
    });
    final result = await widget.repoService.searchRepositories(
      query,
      page: 1,
      forceRefresh: forceRefresh,
    );
    if (!mounted || seq != _searchSeq) return;
    setState(() {
      _searchResults = result.items;
      _searchTotal = result.totalCount;
      _searchPage = result.page;
      _searchHasMore = result.hasMore && !result.fromLocalFallback;
      _searchFromLocal = result.fromLocalFallback;
      _searchNotice = result.notice;
      _searchLoading = false;
    });
    final base = rawQuery.trim();
    if (base.isNotEmpty &&
        result.items.isNotEmpty &&
        !result.fromLocalFallback) {
      widget.settingsService.addSearchHistory(base);
    }
  }

  Future<void> _loadMoreSearch() async {
    if (_searchLoading || _searchLoadingMore || !_searchHasMore) return;
    final query = _effectiveQuery(_searchQuery);
    if (query.isEmpty) return;
    final seq = _searchSeq;
    final nextPage = _searchPage + 1;
    setState(() => _searchLoadingMore = true);
    final result = await widget.repoService.searchRepositories(
      query,
      page: nextPage,
    );
    if (!mounted || seq != _searchSeq) return;
    setState(() {
      final existing = _searchResults ?? const <RepoItem>[];
      final ids = existing.map((e) => e.id).toSet();
      final merged = [...existing];
      for (final item in result.items) {
        if (ids.add(item.id)) merged.add(item);
      }
      _searchResults = merged;
      _searchTotal = result.totalCount > 0 ? result.totalCount : _searchTotal;
      _searchPage = result.page;
      _searchHasMore = result.hasMore && !result.fromLocalFallback;
      _searchFromLocal = result.fromLocalFallback;
      if (result.notice != null) _searchNotice = result.notice;
      _searchLoadingMore = false;
    });
  }

  Future<void> _openFilterSheet(String kind) async {
    if (kind == 'language') {
      final picked = await _pickOption<String>(
        '选择语言',
        [('全部', ''), for (final l in _filterLanguages) (l, l)],
        _filterLanguage ?? '',
      );
      if (picked == null || !mounted) return;
      setState(() => _filterLanguage = picked.isEmpty ? null : picked);
    } else if (kind == 'stars') {
      final picked = await _pickOption<int>(
        'Star 数量',
        const [
          ('不限', 0),
          ('1k 以上', 1000),
          ('10k 以上', 10000),
          ('50k 以上', 50000),
        ],
        _filterStars ?? 0,
      );
      if (picked == null || !mounted) return;
      setState(() => _filterStars = picked == 0 ? null : picked);
    } else {
      final picked = await _pickOption<int>(
        '更新时间',
        const [('不限', 0), ('最近一周', 7), ('最近一月', 30)],
        _filterDays ?? 0,
      );
      if (picked == null || !mounted) return;
      setState(() => _filterDays = picked == 0 ? null : picked);
    }
    _searchDebounce?.cancel();
    _searchFocus.unfocus();
    _runSearch(_searchQuery);
  }

  Future<T?> _pickOption<T>(
    String title,
    List<(String, T)> options,
    T current,
  ) {
    return showModalBottomSheet<T>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final xc = XColors(Theme.of(ctx).brightness == Brightness.dark);
        return Container(
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            16 + MediaQuery.of(ctx).padding.bottom,
          ),
          decoration: BoxDecoration(
            color: xc.cell,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: xc.separator,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: xc.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              for (final (label, value) in options)
                InkWell(
                  onTap: () => Navigator.of(ctx).pop(value),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 13,
                      horizontal: 6,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 16,
                              color: xc.textPrimary,
                            ),
                          ),
                        ),
                        if (value == current)
                          Icon(
                            Icons.check_rounded,
                            size: 19,
                            color: xc.accent,
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  void _onScroll() {
    if (!_scrollController.hasClients || _loading || _loadingMore) return;
    if (_searching) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 550) {
      _loadMore();
    }
  }

  Future<void> _loadInitial({required bool isRefresh}) async {
    if (isRefresh) {
      // Remember the currently displayed top items so refresh pushes fresh ones.
      _lastRefreshIds
        ..clear()
        ..addAll(_items.take(20).map((e) => e.id));
    } else {
      setState(() => _loading = true);
    }

    final batch = await widget.repoService.fetchDiscoverBatch(
      category: _selectedCategory,
      excludeIds: isRefresh ? _lastRefreshIds : <String>{},
      isRefresh: isRefresh,
      pageSize: 15,
    );

    if (!mounted) return;
    setState(() {
      _items
        ..clear()
        ..addAll(batch);
      _seenOnCurrentSession
        ..clear()
        ..addAll(batch.map((e) => e.id));
      _loading = false;
    });
    _prefetchFirstScreen();

    if (isRefresh && _scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
      final xc = XColors(Theme.of(context).brightness == Brightness.dark);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: xc.cell,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            duration: const Duration(seconds: 2),
            content: Text(
              '已为你换上 ${batch.length} 个新项目',
              style: TextStyle(color: xc.textPrimary),
            ),
          ),
        );
    }
  }

  /// Warm the disk cache for the covers/avatars that are about to be seen.
  /// Only local CDN URLs are prefetched so no slow remote fallback is touched.
  void _prefetchFirstScreen() {
    if (_items.isEmpty) return;
    final urls = <String>[];
    for (final item in _items.take(4)) {
      final covers = ImageUrlHelper.coverCandidates(item, localOnly: true);
      if (covers.isNotEmpty) urls.add(covers.first);
    }
    for (final item in _items.take(3)) {
      final avatars = ImageUrlHelper.avatarCandidates(item);
      if (avatars.isNotEmpty) urls.add(avatars.first);
    }
    for (final item in _items.skip(4).take(2)) {
      final covers = ImageUrlHelper.coverCandidates(item, localOnly: true);
      if (covers.isNotEmpty) urls.add(covers.first);
    }
    ImagePrefetcher.instance.enqueue(urls);
  }

  Future<void> _loadMore() async {
    if (_loadingMore) return;
    setState(() => _loadingMore = true);

    final more = await widget.repoService.fetchDiscoverBatch(
      category: _selectedCategory,
      excludeIds: _seenOnCurrentSession,
      isRefresh: false,
      pageSize: 12,
    );

    if (!mounted) return;
    setState(() {
      for (final item in more) {
        _seenOnCurrentSession.add(item.id);
        _items.add(item);
      }
      _loadingMore = false;
    });
  }

  /// Filters hidden repos and puts interest categories first.
  List<RepoItem> get _visibleItems {
    final hidden = widget.settingsService.hiddenIds;
    final items = _items.where((e) => !hidden.contains(e.id)).toList();
    final interests = widget.settingsService.interests;
    if (interests.isEmpty) return items;
    final preferred = <RepoItem>[];
    final others = <RepoItem>[];
    for (final item in items) {
      if (interests.contains(item.category)) {
        preferred.add(item);
      } else {
        others.add(item);
      }
    }
    return [...preferred, ...others];
  }

  /// Instant client-side preview shown while the GitHub search request is in
  /// flight (replaced by remote results as soon as they arrive).
  List<RepoItem> get _localMatches {
    final tokens = _searchQuery
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty && !t.contains(':'))
        .toList();
    if (tokens.isEmpty) return const [];
    return _items.where((item) {
      if (_filterLanguage != null &&
          item.language.toLowerCase() != _filterLanguage!.toLowerCase()) {
        return false;
      }
      if (_filterStars != null && item.stars < _filterStars!) return false;
      final haystack = [
        item.fullName,
        item.description,
        item.descriptionZh ?? '',
        item.language,
      ].join(' ').toLowerCase();
      return tokens.every(haystack.contains);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    // Register dependency so hidden repos / interests updates rebuild the feed.
    SettingsScope.maybeOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final xc = XColors(isDark);
    final topInset = MediaQuery.paddingOf(context).top;
    final searching = _searching;
    final showSuggestions = _searchFocused && !searching;
    _reportSearchState(_searchFocused || searching);

    return PopScope(
      canPop: !_searchFocused && !searching,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _exitSearch();
      },
      child: RefreshIndicator(
        color: xc.accent,
        backgroundColor: xc.cell,
        edgeOffset: topInset + 52,
        displacement: 26,
        onRefresh: () {
          if (searching) {
            return _runSearch(_searchQuery, forceRefresh: true);
          }
          return _loadInitial(isRefresh: true);
        },
        child: CustomScrollView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            LargeTitleBar(
              title: 'GitGet',
              trailingRevealsOnCollapse: true,
              trailing: _buildSearchShortcut(xc),
            ),
            SliverToBoxAdapter(
              child: _buildHeaderControls(
                xc,
                searching: searching,
                showSuggestions: showSuggestions,
              ),
            ),
            if (showSuggestions)
              ..._buildSuggestionsSlivers(xc)
            else if (searching)
              ..._buildSearchSlivers(xc)
            else
              ..._buildDiscoverSlivers(xc),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildDiscoverSlivers(XColors xc) {
    if (_loading) {
      return const [
        SliverToBoxAdapter(child: RepoFeedSkeleton(count: 3)),
      ];
    }
    final items = _visibleItems;
    if (items.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(32, 64, 32, 0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.inbox_outlined,
                  size: 36,
                  color: xc.textTertiary,
                ),
                const SizedBox(height: 12),
                Text(
                  '暂时没有更多项目',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: xc.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '下拉刷新换一批，或到「我的」中恢复已隐藏的项目',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: xc.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ];
    }
    return [
      AnimatedBuilder(
        animation: widget.bookmarkService,
        builder: (context, _) {
          return SliverPadding(
            padding: const EdgeInsets.only(top: 4, bottom: 128),
            sliver: SliverList.builder(
              itemCount: items.length + 1,
              itemBuilder: (context, index) {
                if (index == items.length) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 22),
                    child: Center(
                      child: _loadingMore
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CupertinoActivityIndicator(
                                  radius: 7,
                                  color: xc.textSecondary,
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  '正在加载更多…',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: xc.textSecondary,
                                  ),
                                ),
                              ],
                            )
                          : Text(
                              '继续上滑加载更多',
                              style: TextStyle(
                                fontSize: 13,
                                color: xc.textTertiary,
                              ),
                            ),
                    ),
                  );
                }
                return _buildRepoCard(items[index], 'discover_');
              },
            ),
          );
        },
      ),
    ];
  }

  List<Widget> _buildSuggestionsSlivers(XColors xc) {
    final history = widget.settingsService.searchHistory;
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (history.isNotEmpty) ...[
                Row(
                  children: [
                    Text(
                      '最近搜索',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: xc.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () async {
                        await widget.settingsService.clearSearchHistory();
                        if (mounted) setState(() {});
                      },
                      behavior: HitTestBehavior.opaque,
                      child: Text(
                        '清除',
                        style: TextStyle(fontSize: 13, color: xc.accent),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final h in history)
                      _suggestionChip(
                        xc,
                        h,
                        icon: Icons.history_rounded,
                        onTap: () => _submitSuggestion(h),
                      ),
                  ],
                ),
                const SizedBox(height: 22),
              ],
              Text(
                '热门搜索',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: xc.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final k in _hotKeywords)
                    _suggestionChip(
                      xc,
                      k,
                      icon: Icons.local_fire_department_rounded,
                      onTap: () => _submitSuggestion(k),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                '支持 language:dart、stars:>10000、topic:ai 等 GitHub 搜索语法',
                style: TextStyle(fontSize: 12.5, color: xc.textTertiary),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _suggestionChip(
    XColors xc,
    String label, {
    required VoidCallback onTap,
    IconData? icon,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: xc.fill,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13, color: xc.textSecondary),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                color: xc.textPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildSearchSlivers(XColors xc) {
    final items = _searchResults ?? _localMatches;
    final waitingFirstResult = _searchLoading && _searchResults == null;

    if (items.isEmpty) {
      if (waitingFirstResult) {
        return [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 12),
              child: Row(
                children: [
                  CupertinoActivityIndicator(
                    radius: 7,
                    color: xc.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '正在搜索 GitHub…',
                    style: TextStyle(fontSize: 13, color: xc.textSecondary),
                  ),
                ],
              ),
            ),
          ),
          const SliverToBoxAdapter(child: RepoFeedSkeleton(count: 2)),
        ];
      }
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(32, 56, 32, 0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.search_off_rounded,
                  size: 36,
                  color: xc.textTertiary,
                ),
                const SizedBox(height: 12),
                Text(
                  '没有找到匹配的项目',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: xc.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _searchNotice ??
                      '换个关键词试试，支持 language:dart、stars:>1000 等 GitHub 搜索语法',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.4,
                    color: _searchNotice != null ? xc.orange : xc.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ];
    }

    final String summary;
    if (_searchFromLocal) {
      summary = _searchNotice ?? '已显示本地匹配结果';
    } else if (_searchTotal > items.length) {
      summary = '共 $_searchTotal 个结果 · 按 Star 降序';
    } else {
      summary = '共 ${items.length} 个结果';
    }
    final showFooter = !_searchFromLocal && _searchTotal > items.length;

    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  summary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 16 / 12.5,
                    color: _searchFromLocal ? xc.orange : xc.textSecondary,
                  ),
                ),
              ),
              if (_searchLoading) ...[
                const SizedBox(width: 8),
                CupertinoActivityIndicator(
                  radius: 6,
                  color: xc.textSecondary,
                ),
              ],
            ],
          ),
        ),
      ),
      AnimatedBuilder(
        animation: widget.bookmarkService,
        builder: (context, _) {
          return SliverPadding(
            // The bottom tab bar is hidden while searching, so less tail
            // padding is needed below the last result.
            padding: const EdgeInsets.only(top: 4, bottom: 48),
            sliver: SliverList.builder(
              itemCount: items.length + (showFooter ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == items.length) {
                  return _buildLoadMoreFooter(xc, items.length);
                }
                return _buildRepoCard(items[index], 'search_');
              },
            ),
          );
        },
      ),
    ];
  }

  Widget _buildLoadMoreFooter(XColors xc, int loaded) {
    if (_searchLoadingMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CupertinoActivityIndicator(radius: 7, color: xc.textSecondary),
            const SizedBox(width: 10),
            Text(
              '正在加载更多…',
              style: TextStyle(fontSize: 13, color: xc.textSecondary),
            ),
          ],
        ),
      );
    }
    if (_searchHasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Center(
          child: GestureDetector(
            onTap: _loadMoreSearch,
            behavior: HitTestBehavior.opaque,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: xc.fill,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.expand_more_rounded,
                    size: 18,
                    color: xc.textPrimary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '加载更多',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: xc.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Center(
        child: Text(
          '已显示 $loaded 个结果',
          style: TextStyle(fontSize: 12.5, color: xc.textTertiary),
        ),
      ),
    );
  }

  Future<void> _showItemActions(RepoItem item) async {
    final xc = XColors(Theme.of(context).brightness == Brightness.dark);
    final bookmarked = widget.bookmarkService.isBookmarked(item.id);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          16 + MediaQuery.of(ctx).padding.bottom,
        ),
        decoration: BoxDecoration(
          color: xc.cell,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: xc.separator,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              item.fullName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: xc.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                bookmarked
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: bookmarked ? xc.red : xc.textPrimary,
              ),
              title: Text(
                bookmarked ? '取消收藏' : '收藏',
                style: TextStyle(fontSize: 16, color: xc.textPrimary),
              ),
              onTap: () {
                Navigator.of(ctx).pop();
                widget.bookmarkService.toggleBookmark(item);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading:
                  Icon(Icons.visibility_off_outlined, color: xc.textPrimary),
              title: Text(
                '不感兴趣，隐藏该项目',
                style: TextStyle(fontSize: 16, color: xc.textPrimary),
              ),
              subtitle: Text(
                '可在「我的 → 已隐藏的项目」中恢复',
                style: TextStyle(fontSize: 12.5, color: xc.textSecondary),
              ),
              onTap: () async {
                Navigator.of(ctx).pop();
                await widget.settingsService.hideRepo(item.id);
                if (!mounted) return;
                setState(() {
                  _items.removeWhere((e) => e.id == item.id);
                });
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      behavior: SnackBarBehavior.floating,
                      backgroundColor: xc.cell,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      duration: const Duration(seconds: 2),
                      content: Text(
                        '已隐藏 ${item.fullName}',
                        style: TextStyle(color: xc.textPrimary),
                      ),
                    ),
                  );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRepoCard(RepoItem item, String heroTagPrefix) {
    final bookmarked = widget.bookmarkService.isBookmarked(item.id);
    return GestureDetector(
      onLongPress: () => _showItemActions(item),
      child: RepoCard(
        item: item,
        isBookmarked: bookmarked,
        heroTagPrefix: heroTagPrefix,
        translationService: widget.translationService,
        onTap: () {
          widget.settingsService.markRead(item.id);
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => DetailPage(
                item: item,
                bookmarkService: widget.bookmarkService,
                heroTagPrefix: heroTagPrefix,
                translationService: widget.translationService,
                repoService: widget.repoService,
                settingsService: widget.settingsService,
              ),
            ),
          );
        },
        onBookmarkTap: () => widget.bookmarkService.toggleBookmark(item),
      ),
    );
  }

  Widget _buildSearchShortcut(XColors xc) {
    return Semantics(
      button: true,
      label: '搜索',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (_scrollController.hasClients && _scrollController.offset > 0) {
            _scrollController.animateTo(
              0,
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic,
            );
          }
          Future.delayed(const Duration(milliseconds: 220), () {
            if (mounted) _searchFocus.requestFocus();
          });
        },
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: xc.fill, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: Icon(
            Icons.search_rounded,
            size: 19,
            color: xc.textPrimary,
          ),
        ),
      ),
    );
  }

  Widget _buildFilterBar(XColors xc) {
    final chips = <Widget>[
      _filterChip(
        xc,
        label: _filterLanguage ?? '语言',
        active: _filterLanguage != null,
        onTap: () => _openFilterSheet('language'),
      ),
      _filterChip(
        xc,
        label:
            _filterStars == null ? 'Star' : 'Star ≥ ${_filterStars! ~/ 1000}k',
        active: _filterStars != null,
        onTap: () => _openFilterSheet('stars'),
      ),
      _filterChip(
        xc,
        label:
            _filterDays == null ? '更新时间' : (_filterDays == 7 ? '最近一周' : '最近一月'),
        active: _filterDays != null,
        onTap: () => _openFilterSheet('time'),
      ),
      if (_hasActiveFilters)
        GestureDetector(
          onTap: () {
            setState(() {
              _filterLanguage = null;
              _filterStars = null;
              _filterDays = null;
            });
            if (_searchQuery.trim().isEmpty) {
              setState(_resetSearchState);
            } else {
              _runSearch(_searchQuery);
            }
          },
          behavior: HitTestBehavior.opaque,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            child: Text(
              '重置',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: xc.accent,
              ),
            ),
          ),
        ),
    ];
    return SizedBox(
      height: 32,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: chips.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) => chips[i],
      ),
    );
  }

  Widget _filterChip(
    XColors xc, {
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? xc.accent : xc.fill,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: active ? Colors.white : xc.textSecondary,
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.expand_more_rounded,
              size: 15,
              color: active ? Colors.white : xc.textTertiary,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderControls(
    XColors xc, {
    required bool searching,
    required bool showSuggestions,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              height: 40,
              decoration: BoxDecoration(
                color: xc.fill,
                borderRadius: BorderRadius.circular(12),
              ),
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocus,
                onChanged: _onSearchChanged,
                onSubmitted: (value) {
                  _searchDebounce?.cancel();
                  final q = value.trim();
                  if (q.isEmpty && !_hasActiveFilters) return;
                  _searchFocus.unfocus();
                  _runSearch(q);
                },
                textInputAction: TextInputAction.search,
                style: TextStyle(fontSize: 16, color: xc.textPrimary),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: '搜索 GitHub 项目，如 flutter',
                  hintStyle: TextStyle(
                    fontSize: 15,
                    color: xc.textSecondary.withValues(alpha: 0.75),
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    size: 19,
                    color: xc.textSecondary,
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 38,
                    minHeight: 20,
                  ),
                  suffixIcon: (!_searchFocused &&
                          _searchQuery.isEmpty &&
                          !_hasActiveFilters)
                      ? null
                      : GestureDetector(
                          onTap: () {
                            if (_searchQuery.trim().isEmpty &&
                                !_hasActiveFilters) {
                              // Focused but empty: tapping X exits search.
                              _searchFocus.unfocus();
                            } else {
                              _clearSearch();
                            }
                          },
                          behavior: HitTestBehavior.opaque,
                          child: Icon(
                            Icons.cancel_rounded,
                            size: 17,
                            color: xc.textTertiary,
                          ),
                        ),
                  suffixIconConstraints: const BoxConstraints(
                    minWidth: 34,
                    minHeight: 20,
                  ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ),
          if (searching) ...[
            const SizedBox(height: 10),
            _buildFilterBar(xc),
            const SizedBox(height: 8),
          ] else if (!showSuggestions) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 34,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: _categories.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final cat = _categories[index];
                  final active = cat == _selectedCategory;
                  return GestureDetector(
                    onTap: () {
                      if (active) return;
                      setState(() => _selectedCategory = cat);
                      _loadInitial(isRefresh: false);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: active ? xc.textPrimary : xc.fill,
                        borderRadius: BorderRadius.circular(17),
                      ),
                      child: Text(
                        cat,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight:
                              active ? FontWeight.w600 : FontWeight.w500,
                          letterSpacing: -0.1,
                          color: active ? xc.bg : xc.textSecondary,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
          ] else
            const SizedBox(height: 12),
        ],
      ),
    );
  }
}
