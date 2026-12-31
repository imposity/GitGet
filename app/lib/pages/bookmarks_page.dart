import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/repo_item.dart';
import '../services/bookmark_service.dart';
import '../services/repo_service.dart';
import '../services/settings_service.dart';
import '../services/translation_service.dart';
import '../theme/x_theme.dart';
import '../widgets/large_title_bar.dart';
import '../widgets/repo_card.dart';
import 'detail_page.dart';

class BookmarksPage extends StatefulWidget {
  final BookmarkService bookmarkService;
  final TranslationService translationService;
  final SettingsService settingsService;
  final RepoService? repoService;

  const BookmarksPage({
    super.key,
    required this.bookmarkService,
    required this.translationService,
    required this.settingsService,
    this.repoService,
  });

  @override
  State<BookmarksPage> createState() => _BookmarksPageState();
}

class _BookmarksPageState extends State<BookmarksPage> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String? _language;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _hasFilter => _query.trim().isNotEmpty || _language != null;

  List<RepoItem> _filtered(List<RepoItem> items) {
    final q = _query.trim().toLowerCase();
    return items.where((item) {
      if (_language != null && item.language != _language) return false;
      if (q.isEmpty) return true;
      final haystack = [
        item.name,
        item.owner,
        item.fullName,
        item.description,
        item.descriptionZh ?? '',
        item.language,
        item.category,
      ].join(' ').toLowerCase();
      return haystack.contains(q);
    }).toList();
  }

  List<String> _languagesOf(List<RepoItem> items) {
    final counts = <String, int>{};
    for (final item in items) {
      if (item.language.trim().isEmpty) continue;
      counts[item.language] = (counts[item.language] ?? 0) + 1;
    }
    final langs = counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    return langs;
  }

  void _clearFilter() {
    _searchController.clear();
    setState(() {
      _query = '';
      _language = null;
    });
  }

  Future<void> _exportMarkdown(List<RepoItem> items) async {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final stamp =
        '${now.year}-${two(now.month)}-${two(now.day)} ${two(now.hour)}:${two(now.minute)}';

    final buffer = StringBuffer()
      ..writeln('# GitGet 收藏夹')
      ..writeln()
      ..writeln('> 导出时间：$stamp · 共 ${items.length} 个项目')
      ..writeln();

    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      final desc = (item.descriptionZh?.trim().isNotEmpty ?? false)
          ? item.descriptionZh!.trim()
          : item.description.trim();
      buffer
        ..writeln('## ${i + 1}. ${item.fullName}')
        ..writeln()
        ..writeln('- 链接：${item.url}')
        ..writeln(
          '- 语言：${item.language} · 分类：#${item.category} · Star：${item.formattedStars} · Fork：${item.forks}',
        );
      if (desc.isNotEmpty) {
        buffer
          ..writeln()
          ..writeln(desc);
      }
      buffer.writeln();
    }

    await Clipboard.setData(ClipboardData(text: buffer.toString().trimRight()));
    if (!mounted) return;
    final xc = XColors(Theme.of(context).brightness == Brightness.dark);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: xc.cell,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        content: Text(
          '已复制 Markdown（${items.length} 个项目）',
          style: TextStyle(color: xc.textPrimary),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final xc = XColors(Theme.of(context).brightness == Brightness.dark);

    return AnimatedBuilder(
      animation: widget.bookmarkService,
      builder: (context, _) {
        final items = widget.bookmarkService.items;
        final filtered = _filtered(items);
        final languages = _languagesOf(items);

        return CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            LargeTitleBar(
              title: '收藏',
              trailing: items.isEmpty
                  ? null
                  : Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${items.length} 个项目',
                            style: TextStyle(
                              fontSize: 15,
                              color: xc.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Semantics(
                            button: true,
                            label: '导出 Markdown',
                            child: GestureDetector(
                              onTap: () => _exportMarkdown(filtered),
                              behavior: HitTestBehavior.opaque,
                              child: SizedBox(
                                width: 38,
                                height: 38,
                                child: Icon(
                                  Icons.ios_share_rounded,
                                  size: 19,
                                  color: xc.accent,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
            if (items.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.only(top: 44),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: xc.fill,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.bookmark_border_rounded,
                          size: 30,
                          color: xc.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        '还没有收藏',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.3,
                          color: xc.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 48),
                        child: Text(
                          '在发现或趋势中点击心形按钮，把感兴趣的项目保存在这里。',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.4,
                            color: xc.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              SliverToBoxAdapter(child: _buildSearchField(xc)),
              if (languages.length > 1)
                SliverToBoxAdapter(
                  child: _buildLanguageBar(xc, languages),
                ),
              if (filtered.isEmpty)
                SliverToBoxAdapter(child: _buildNoMatch(xc))
              else
                SliverPadding(
                  padding: const EdgeInsets.only(top: 4, bottom: 128),
                  sliver: SliverList.builder(
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final item = filtered[index];
                      return RepoCard(
                        item: item,
                        isBookmarked: true,
                        heroTagPrefix: 'bookmark_',
                        translationService: widget.translationService,
                        onTap: () {
                          widget.settingsService.markRead(item.id);
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => DetailPage(
                                item: item,
                                bookmarkService: widget.bookmarkService,
                                heroTagPrefix: 'bookmark_',
                                translationService: widget.translationService,
                                repoService: widget.repoService,
                                settingsService: widget.settingsService,
                              ),
                            ),
                          );
                        },
                        onBookmarkTap: () =>
                            widget.bookmarkService.toggleBookmark(item),
                      );
                    },
                  ),
                ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildSearchField(XColors xc) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 10),
      child: Container(
        height: 40,
        decoration: BoxDecoration(
          color: xc.fill,
          borderRadius: BorderRadius.circular(12),
        ),
        child: TextField(
          controller: _searchController,
          onChanged: (value) => setState(() => _query = value),
          textInputAction: TextInputAction.search,
          style: TextStyle(fontSize: 16, color: xc.textPrimary),
          decoration: InputDecoration(
            isDense: true,
            border: InputBorder.none,
            hintText: '搜索收藏的项目',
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
            suffixIcon: _query.isEmpty
                ? null
                : GestureDetector(
                    onTap: () {
                      _searchController.clear();
                      setState(() => _query = '');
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
          ),
        ),
      ),
    );
  }

  Widget _buildLanguageBar(XColors xc, List<String> languages) {
    final chips = <Widget>[
      _chip(
        xc,
        label: '全部',
        active: _language == null,
        onTap: () => setState(() => _language = null),
      ),
      for (final lang in languages)
        _chip(
          xc,
          label: lang,
          active: _language == lang,
          onTap: () => setState(() {
            _language = _language == lang ? null : lang;
          }),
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

  Widget _chip(
    XColors xc, {
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? xc.accent : xc.fill,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: active ? Colors.white : xc.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildNoMatch(XColors xc) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 56, 32, 0),
      child: Column(
        children: [
          Icon(Icons.search_off_rounded, size: 34, color: xc.textTertiary),
          const SizedBox(height: 12),
          Text(
            '没有匹配的收藏',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: xc.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '换个关键词或清除筛选条件试试',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: xc.textSecondary),
          ),
          const SizedBox(height: 16),
          if (_hasFilter)
            GestureDetector(
              onTap: _clearFilter,
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: xc.fill,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  '清除筛选',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: xc.accent,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
