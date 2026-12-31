import 'package:flutter/material.dart';

import '../services/bookmark_service.dart';
import '../services/translation_service.dart';
import '../theme/x_theme.dart';
import '../widgets/repo_card.dart';
import 'detail_page.dart';

class BookmarksPage extends StatelessWidget {
  final BookmarkService bookmarkService;
  final TranslationService translationService;

  const BookmarksPage({
    super.key,
    required this.bookmarkService,
    required this.translationService,
  });

  @override
  Widget build(BuildContext context) {
    final xc = XColors(Theme.of(context).brightness == Brightness.dark);

    return AnimatedBuilder(
      animation: bookmarkService,
      builder: (context, _) {
        final items = bookmarkService.items;
        return CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverAppBar.large(
              pinned: true,
              backgroundColor: xc.bg,
              surfaceTintColor: Colors.transparent,
              shadowColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              title: const Text('收藏'),
              actions: [
                if (items.isNotEmpty)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 20),
                      child: Text(
                        '${items.length} 个项目',
                        style: TextStyle(
                          fontSize: 15,
                          color: xc.textSecondary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (items.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.only(top: 56),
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
            else
              SliverPadding(
                padding: const EdgeInsets.only(top: 4, bottom: 128),
                sliver: SliverList.builder(
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return RepoCard(
                      item: item,
                      isBookmarked: true,
                      heroTagPrefix: 'bookmark_',
                      translationService: translationService,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => DetailPage(
                              item: item,
                              bookmarkService: bookmarkService,
                              heroTagPrefix: 'bookmark_',
                              translationService: translationService,
                            ),
                          ),
                        );
                      },
                      onBookmarkTap: () => bookmarkService.toggleBookmark(item),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}
