import 'package:flutter/material.dart';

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

  /// Reports whether the page is currently in search mode (search field
  /// focused or query entered) so the host can hide the bottom tab bar and
  /// restore it once search ends.
  final ValueChanged<bool>? onSearchStateChanged;

  const BookmarksPage({
    super.key,
    required this.bookmarkService,
    required this.translationService,
    required this.settingsService,
    this.repoService,
    this.onSearchStateChanged,
  });

  @override
  State<BookmarksPage> createState() => _BookmarksPageState();
}

class _BookmarksPageState extends State<BookmarksPage> {
  /// Content is centered and capped at this width on tablets / landscape.
  static const double _maxContentWidth = 720;

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  String _query = '';
  String? _language;
  bool _searchFocused = false;
  bool? _reportedSearchActive;

  bool get _searchActive => _searchFocused || _query.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(_onSearchFocusChanged);
  }

  @override
  void dispose() {
    _searchFocus.removeListener(_onSearchFocusChanged);
    _searchFocus.dispose();
    _searchController.dispose();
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
    _searchFocus.unfocus();
    setState(() {
      _query = '';
      _language = null;
    });
  }

  /// Ends search: clears the query and dismisses the keyboard, which also
  /// restores the bottom tab bar.
  void _exitSearch() {
    if (_query.isNotEmpty) {
      _searchController.clear();
      setState(() => _query = '');
    }
    _searchFocus.unfocus();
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
        final searchActive = _searchActive;
        _reportSearchState(searchActive);

        return LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final extra =
                width > _maxContentWidth ? (width - _maxContentWidth) / 2 : 0.0;
            // RepoCard carries a 16dp horizontal margin, so aligning the
            // search field and scope bar to the same edge keeps every row on
            // one vertical grid line.
            final side = extra + 16.0;

            return PopScope(
              canPop: !searchActive,
              onPopInvokedWithResult: (didPop, _) {
                if (didPop) return;
                _exitSearch();
              },
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  const LargeTitleBar(),
                  if (items.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _buildEmptyState(xc, side),
                    )
                  else ...[
                    SliverToBoxAdapter(
                      child: _buildSearchField(xc, side),
                    ),
                    if (languages.length > 1)
                      SliverToBoxAdapter(
                        child: _buildLanguageBar(xc, languages, side),
                      ),
                    if (filtered.isEmpty)
                      SliverToBoxAdapter(
                        child: _buildNoMatch(xc, side),
                      )
                    else
                      SliverPadding(
                        padding: EdgeInsets.only(
                          top: 8,
                          // The tab bar is hidden while searching.
                          bottom: searchActive ? 48 : 128,
                          left: extra,
                          right: extra,
                        ),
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
                                      translationService:
                                          widget.translationService,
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
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildEmptyState(XColors xc, double side) {
    return Center(
      child: Padding(
        padding: EdgeInsets.fromLTRB(side + 12, 0, side + 12, 96),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: xc.fill,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.bookmark_border_rounded,
                  size: 32,
                  color: xc.textTertiary,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                '还没有收藏',
                style: TextStyle(
                  fontSize: 20,
                  height: 1.25,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.3,
                  color: xc.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '在发现或趋势中点击心形按钮，把感兴趣的项目保存在这里。',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.45,
                  color: xc.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchField(XColors xc, double side) {
    final showClear = _searchFocused || _query.isNotEmpty;
    return Padding(
      padding: EdgeInsets.fromLTRB(side, 4, side, 10),
      child: Container(
        height: 40,
        decoration: BoxDecoration(
          color: xc.fill,
          borderRadius: BorderRadius.circular(12),
        ),
        child: TextField(
          controller: _searchController,
          focusNode: _searchFocus,
          onChanged: (value) => setState(() => _query = value),
          onSubmitted: (_) => _searchFocus.unfocus(),
          textInputAction: TextInputAction.search,
          textAlignVertical: TextAlignVertical.center,
          style: TextStyle(fontSize: 16, color: xc.textPrimary),
          cursorColor: xc.accent,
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
            suffixIcon: !showClear
                ? null
                : Semantics(
                    button: true,
                    label: '清除搜索',
                    child: GestureDetector(
                      onTap: _exitSearch,
                      behavior: HitTestBehavior.opaque,
                      child: Icon(
                        Icons.cancel_rounded,
                        size: 17,
                        color: xc.textTertiary,
                      ),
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
    );
  }

  Widget _buildLanguageBar(XColors xc, List<String> languages, double side) {
    final labels = <String>['全部', ...languages];
    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: side),
        itemCount: labels.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final label = labels[index];
          final active = index == 0 ? _language == null : _language == label;
          return GestureDetector(
            onTap: () {
              setState(() {
                if (index == 0) {
                  _language = null;
                } else {
                  _language = _language == label ? null : label;
                }
              });
            },
            behavior: HitTestBehavior.opaque,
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
                label,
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
    );
  }

  Widget _buildNoMatch(XColors xc, double side) {
    return Padding(
      padding: EdgeInsets.fromLTRB(side, 64, side, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.search_off_rounded,
            size: 36,
            color: xc.textTertiary,
          ),
          const SizedBox(height: 14),
          Text(
            '没有匹配的收藏',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              height: 1.3,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.2,
              color: xc.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '换个关键词或清除筛选条件试试',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              height: 1.4,
              color: xc.textSecondary,
            ),
          ),
          if (_hasFilter) ...[
            const SizedBox(height: 18),
            GestureDetector(
              onTap: _clearFilter,
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: xc.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(17),
                ),
                child: Text(
                  '清除筛选',
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.15,
                    fontWeight: FontWeight.w600,
                    color: xc.accent,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
