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

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadInitial(isRefresh: false);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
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

  List<RepoItem> get _filteredItems {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _items;
    return _items.where((item) {
      return item.fullName.toLowerCase().contains(q) ||
          item.description.toLowerCase().contains(q) ||
          (item.descriptionZh?.toLowerCase().contains(q) ?? false) ||
          item.language.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final xc = XColors(isDark);
    final filtered = _filteredItems;
    final topInset = MediaQuery.of(context).padding.top;
    final showFooter = _searchQuery.trim().isEmpty;

    return RefreshIndicator(
      color: xc.accent,
      backgroundColor: xc.cell,
      edgeOffset: topInset + 52,
      displacement: 26,
      onRefresh: () => _loadInitial(isRefresh: true),
      child: CustomScrollView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          LargeTitleBar(
            title: 'GitGet',
            trailingRevealsOnCollapse: true,
            trailing: _buildSearchShortcut(xc),
          ),
          SliverToBoxAdapter(child: _buildHeaderControls(xc)),
          if (_loading)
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
            )
          else if (filtered.isEmpty)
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
            )
          else
            AnimatedBuilder(
              animation: widget.bookmarkService,
              builder: (context, _) {
                return SliverPadding(
                  padding: const EdgeInsets.only(top: 4, bottom: 128),
                  sliver: SliverList.builder(
                    itemCount: filtered.length + (showFooter ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index == filtered.length) {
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

                      final item = filtered[index];
                      final bookmarked =
                          widget.bookmarkService.isBookmarked(item.id);
                      return RepoCard(
                        item: item,
                        isBookmarked: bookmarked,
                        heroTagPrefix: 'discover_',
                        translationService: widget.translationService,
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => DetailPage(
                                item: item,
                                bookmarkService: widget.bookmarkService,
                                heroTagPrefix: 'discover_',
                                translationService: widget.translationService,
                              ),
                            ),
                          );
                        },
                        onBookmarkTap: () =>
                            widget.bookmarkService.toggleBookmark(item),
                      );
                    },
                  ),
                );
              },
            ),
        ],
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

  Widget _buildHeaderControls(XColors xc) {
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
                onChanged: (v) => setState(() => _searchQuery = v),
                textInputAction: TextInputAction.search,
                style: TextStyle(fontSize: 16, color: xc.textPrimary),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: '搜索项目、语言或标签',
                  hintStyle: TextStyle(
                    fontSize: 16,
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
                          onTap: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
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
                        fontWeight: active ? FontWeight.w600 : FontWeight.w500,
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
        ],
      ),
    );
  }
}
