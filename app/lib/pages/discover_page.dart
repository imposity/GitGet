import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';

import '../models/repo_item.dart';
import '../services/bookmark_service.dart';
import '../services/repo_service.dart';
import '../widgets/repo_card.dart';
import 'detail_page.dart';

class DiscoverPage extends StatefulWidget {
  final RepoService repoService;
  final BookmarkService bookmarkService;

  const DiscoverPage({
    super.key,
    required this.repoService,
    required this.bookmarkService,
  });

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
  static const List<String> _categories = [
    '全部',
    'AI',
    'Frontend',
    'Mobile',
    'Backend',
    'Tools',
    'Game',
  ];

  String _selectedCategory = '全部';
  String _searchQuery = '';
  bool _loading = true;
  TrendingFeed? _feed;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final feed = await widget.repoService.fetchTrending(period: 'daily');
    if (!mounted) return;
    setState(() {
      _feed = feed;
      _loading = false;
    });
  }

  List<RepoItem> get _filteredItems {
    final items = _feed?.items ?? const <RepoItem>[];
    return items.where((item) {
      final matchesCategory =
          _selectedCategory == '全部' || item.category == _selectedCategory;
      final q = _searchQuery.trim().toLowerCase();
      final matchesQuery = q.isEmpty ||
          item.fullName.toLowerCase().contains(q) ||
          item.description.toLowerCase().contains(q) ||
          item.language.toLowerCase().contains(q);
      return matchesCategory && matchesQuery;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredItems;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        titleSpacing: 16,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFFF2442),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'GitGet',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F3F5),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: TextField(
                  onChanged: (v) => setState(() => _searchQuery = v),
                  style: const TextStyle(fontSize: 13.5),
                  decoration: const InputDecoration(
                    hintText: '搜索开源项目、语言或关键词...',
                    hintStyle: TextStyle(
                      fontSize: 13,
                      color: Color(0xFF8C959F),
                    ),
                    prefixIcon: Icon(
                      Icons.search,
                      size: 18,
                      color: Color(0xFF8C959F),
                    ),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(vertical: 8),
                  ),
                ),
              ),
            ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(44),
          child: SizedBox(
            height: 44,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              scrollDirection: Axis.horizontal,
              itemCount: _categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final cat = _categories[index];
                final active = cat == _selectedCategory;
                return ChoiceChip(
                  label: Text(cat),
                  selected: active,
                  onSelected: (_) => setState(() => _selectedCategory = cat),
                  selectedColor: const Color(0xFFFF2442).withOpacity(0.12),
                  backgroundColor: const Color(0xFFF2F3F5),
                  labelStyle: TextStyle(
                    fontSize: 12.5,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color: active
                        ? const Color(0xFFFF2442)
                        : const Color(0xFF57606A),
                  ),
                  side: BorderSide.none,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                );
              },
            ),
          ),
        ),
      ),
      body: RefreshIndicator(
        color: const Color(0xFFFF2442),
        onRefresh: _loadData,
        child: _loading
            ? const Center(
                child: CircularProgressIndicator(color: Color(0xFFFF2442)),
              )
            : filtered.isEmpty
                ? ListView(
                    children: const [
                      SizedBox(height: 120),
                      Center(
                        child: Text(
                          '暂无匹配的项目，试试下拉刷新或切换分类',
                          style: TextStyle(color: Color(0xFF8C959F)),
                        ),
                      ),
                    ],
                  )
                : AnimatedBuilder(
                    animation: widget.bookmarkService,
                    builder: (context, _) {
                      return MasonryGridView.count(
                        padding: const EdgeInsets.all(10),
                        crossAxisCount: 2,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final item = filtered[index];
                          final bookmarked =
                              widget.bookmarkService.isBookmarked(item.id);
                          return RepoCard(
                            item: item,
                            isBookmarked: bookmarked,
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => DetailPage(
                                    item: item,
                                    bookmarkService: widget.bookmarkService,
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
    );
  }
}
