import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/repo_item.dart';
import '../services/bookmark_service.dart';
import '../services/repo_service.dart';
import '../services/translation_service.dart';
import '../theme/x_theme.dart';
import '../widgets/large_title_bar.dart';
import '../widgets/repo_card.dart';
import 'detail_page.dart';

class DiscoverPage extends StatefulWidget {
  final RepoService repoService;
  final BookmarkService bookmarkService;
  final TranslationService translationService;

  const DiscoverPage({
    super.key,
    required this.repoService,
    required this.bookmarkService,
    required this.translationService,
  });

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
  static const List<String> _categories = [
    '为你推荐',
    'AI',
    'Frontend',
    'Mobile',
    'Backend',
    'Tools',
    'Game',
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

  Timer? _searchDebounce;
  int _searchSeq = 0;
  List<RepoItem>? _searchResults;
  int _searchTotal = 0;
  bool _searchLoading = false;
  bool _searchFromLocal = false;
  String? _searchNotice;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadInitial(isRefresh: false);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    final query = value.trim();
    _searchDebounce?.cancel();
    setState(() {
      _searchQuery = value;
      if (query.isEmpty) {
        _searchSeq++;
        _searchLoading = false;
        _searchResults = null;
        _searchTotal = 0;
        _searchFromLocal = false;
        _searchNotice = null;
      } else {
        _searchLoading = true;
        _searchNotice = null;
      }
    });
    if (query.isEmpty) return;
    _searchDebounce = Timer(const Duration(milliseconds: 450), () {
      _runSearch(query);
    });
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchSeq++;
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _searchLoading = false;
      _searchResults = null;
      _searchTotal = 0;
      _searchFromLocal = false;
      _searchNotice = null;
    });
  }

  Future<void> _runSearch(String query, {bool forceRefresh = false}) async {
    final seq = ++_searchSeq;
    setState(() {
      _searchLoading = true;
      _searchNotice = null;
    });
    final result = await widget.repoService.searchRepositories(
      query,
      forceRefresh: forceRefresh,
    );
    if (!mounted || seq != _searchSeq) return;
    setState(() {
      _searchResults = result.items;
      _searchTotal = result.totalCount;
      _searchFromLocal = result.fromLocalFallback;
      _searchNotice = result.notice;
      _searchLoading = false;
    });
  }

  void _onScroll() {
    if (!_scrollController.hasClients || _loading || _loadingMore) return;
    if (_searchQuery.trim().isNotEmpty) return;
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final xc = XColors(isDark);
    final topInset = MediaQuery.paddingOf(context).top;
    final searching = _searchQuery.trim().isNotEmpty;

    return RefreshIndicator(
      color: xc.accent,
      backgroundColor: xc.cell,
      edgeOffset: topInset + 52,
      displacement: 26,
      onRefresh: () {
        final q = _searchQuery.trim();
        if (q.isNotEmpty) return _runSearch(q, forceRefresh: true);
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
            child: _buildHeaderControls(xc, searching: searching),
          ),
          ...(searching ? _buildSearchSlivers(xc) : _buildDiscoverSlivers(xc)),
        ],
      ),
    );
  }

  List<Widget> _buildDiscoverSlivers(XColors xc) {
    if (_loading) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: const EdgeInsets.only(top: 80),
            child: Align(
              alignment: Alignment.topCenter,
              child: CupertinoActivityIndicator(
                radius: 13,
                color: xc.textSecondary,
              ),
            ),
          ),
        ),
      ];
    }
    if (_items.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: const EdgeInsets.only(top: 72),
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
                const SizedBox(height: 4),
                Text(
                  '换个关键词，或下拉刷新换一批',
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
              itemCount: _items.length + 1,
              itemBuilder: (context, index) {
                if (index == _items.length) {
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
                return _buildRepoCard(_items[index], 'discover_');
              },
            ),
          );
        },
      ),
    ];
  }

  List<Widget> _buildSearchSlivers(XColors xc) {
    final items = _searchResults ?? _localMatches;
    final waitingFirstResult = _searchLoading && _searchResults == null;

    if (items.isEmpty) {
      if (waitingFirstResult) {
        return [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.only(top: 80),
              child: Align(
                alignment: Alignment.topCenter,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CupertinoActivityIndicator(
                      radius: 13,
                      color: xc.textSecondary,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      '正在搜索 GitHub…',
                      style: TextStyle(
                        fontSize: 14,
                        color: xc.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ];
      }
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(32, 64, 32, 0),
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
      summary = '共 $_searchTotal 个结果 · 显示 Star 最高的 ${items.length} 个';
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
            padding: const EdgeInsets.only(top: 4, bottom: 128),
            sliver: SliverList.builder(
              itemCount: items.length + (showFooter ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == items.length) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        '仅展示 Star 最高的 ${items.length} 个项目',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: xc.textTertiary,
                        ),
                      ),
                    ),
                  );
                }
                return _buildRepoCard(items[index], 'search_');
              },
            ),
          );
        },
      ),
    ];
  }

  Widget _buildRepoCard(RepoItem item, String heroTagPrefix) {
    final bookmarked = widget.bookmarkService.isBookmarked(item.id);
    return RepoCard(
      item: item,
      isBookmarked: bookmarked,
      heroTagPrefix: heroTagPrefix,
      translationService: widget.translationService,
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => DetailPage(
              item: item,
              bookmarkService: widget.bookmarkService,
              heroTagPrefix: heroTagPrefix,
              translationService: widget.translationService,
            ),
          ),
        );
      },
      onBookmarkTap: () => widget.bookmarkService.toggleBookmark(item),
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

  Widget _buildHeaderControls(XColors xc, {required bool searching}) {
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
                  if (q.isNotEmpty) _runSearch(q);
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
                  suffixIcon: _searchQuery.isEmpty
                      ? null
                      : GestureDetector(
                          onTap: _clearSearch,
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
          if (!searching) ...[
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
          ],
          SizedBox(height: searching ? 12 : 10),
        ],
      ),
    );
  }
}
