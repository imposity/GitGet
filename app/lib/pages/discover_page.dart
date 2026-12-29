import 'package:flutter/material.dart';

import '../models/repo_item.dart';
import '../services/bookmark_service.dart';
import '../services/repo_service.dart';
import '../services/translation_service.dart';
import '../theme/x_theme.dart';
import '../widgets/glass_widgets.dart';
import '../widgets/repo_card.dart';
import 'detail_page.dart';

class DiscoverPage extends StatefulWidget {
  final RepoService repoService;
  final BookmarkService bookmarkService;
  final TranslationService translationService;
  final VoidCallback onToggleTheme;

  const DiscoverPage({
    super.key,
    required this.repoService,
    required this.bookmarkService,
    required this.translationService,
    required this.onToggleTheme,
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
  final List<RepoItem> _items = [];
  final Set<String> _seenOnCurrentSession = {};
  final Set<String> _lastRefreshIds = {};

  String _selectedCategory = '为你推荐';
  String _searchQuery = '';
  bool _showSearch = false;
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
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
      );
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            duration: const Duration(seconds: 2),
            content: Text('已为你换上 ${batch.length} 个新项目'),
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
        if (_seenOnCurrentSession.add(item.id)) {
          _items.add(item);
        } else {
          // Allow endless scrolling if the pool cycles after many pages offline.
          _items.add(item);
        }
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

    return Stack(
      children: [
        RefreshIndicator(
          color: XTheme.blue,
          edgeOffset: topInset + 108,
          onRefresh: () => _loadInitial(isRefresh: true),
          child: _loading
              ? const Center(
                  child: CircularProgressIndicator(color: XTheme.blue),
                )
              : filtered.isEmpty
                  ? ListView(
                      padding: EdgeInsets.only(top: topInset + 150),
                      children: [
                        Center(
                          child: Text(
                            '暂无匹配的项目，试试下拉刷新换一批',
                            style: TextStyle(color: xc.textSecondary),
                          ),
                        ),
                      ],
                    )
                  : AnimatedBuilder(
                      animation: widget.bookmarkService,
                      builder: (context, _) {
                        return ListView.builder(
                          controller: _scrollController,
                          padding: EdgeInsets.only(
                            top: topInset + 114,
                            bottom: 100,
                          ),
                          itemCount: filtered.length + (showFooter ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (index == filtered.length) {
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 20,
                                ),
                                child: Center(
                                  child: _loadingMore
                                      ? Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: XTheme.blue,
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Text(
                                              '正在挖掘更多开源项目...',
                                              style: TextStyle(
                                                fontSize: 13,
                                                color: xc.textSecondary,
                                              ),
                                            ),
                                          ],
                                        )
                                      : Text(
                                          '继续下滑加载更多 · 下拉换一批',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: xc.textSecondary,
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
                                      translationService:
                                          widget.translationService,
                                    ),
                                  ),
                                );
                              },
                              onBookmarkTap: () =>
                                  widget.bookmarkService.toggleBookmark(item),
                            );
                          },
                        );
                      },
                    ),
        ),
        // Floating Frosted Glass Header
        Positioned(
          top: topInset + 8,
          left: 14,
          right: 14,
          child: GlassPanel(
            blur: 20,
            borderRadius: BorderRadius.circular(24),
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [XTheme.blue, XTheme.indigo],
                        ),
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [
                          BoxShadow(
                            color: XTheme.blue.withValues(alpha: 0.45),
                            blurRadius: 10,
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        'G',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _showSearch
                          ? Container(
                              height: 34,
                              decoration: BoxDecoration(
                                color: xc.surface,
                                borderRadius: BorderRadius.circular(17),
                                border: Border.all(color: xc.border),
                              ),
                              child: TextField(
                                autofocus: true,
                                onChanged: (v) =>
                                    setState(() => _searchQuery = v),
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: xc.textPrimary,
                                ),
                                decoration: InputDecoration(
                                  hintText: '搜索开源项目或语言...',
                                  hintStyle: TextStyle(
                                    fontSize: 13,
                                    color: xc.textSecondary,
                                  ),
                                  border: InputBorder.none,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                ),
                              ),
                            )
                          : Text(
                              'GitGet',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                                color: xc.textPrimary,
                              ),
                            ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        _showSearch ? Icons.close : Icons.search_rounded,
                        color: xc.textPrimary,
                        size: 21,
                      ),
                      onPressed: () {
                        setState(() {
                          _showSearch = !_showSearch;
                          if (!_showSearch) _searchQuery = '';
                        });
                      },
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        isDark
                            ? Icons.light_mode_rounded
                            : Icons.dark_mode_rounded,
                        color: xc.textPrimary,
                        size: 20,
                      ),
                      onPressed: widget.onToggleTheme,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 30,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _categories.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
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
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: active ? XTheme.blue : xc.surface,
                            borderRadius: BorderRadius.circular(15),
                            border: Border.all(
                              color: active ? XTheme.blue : xc.border,
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            cat,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight:
                                  active ? FontWeight.w700 : FontWeight.w500,
                              color: active ? Colors.white : xc.textSecondary,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
