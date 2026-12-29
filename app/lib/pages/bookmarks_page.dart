import 'package:flutter/material.dart';

import '../services/bookmark_service.dart';
import '../services/translation_service.dart';
import '../theme/x_theme.dart';
import '../widgets/glass_widgets.dart';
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
    final topInset = MediaQuery.of(context).padding.top;

    return Stack(
      children: [
        AnimatedBuilder(
          animation: bookmarkService,
          builder: (context, _) {
            final items = bookmarkService.items;
            if (items.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: GlassCard(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: XTheme.blue.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.bookmark_border_rounded,
                            size: 28,
                            color: XTheme.blue,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          '将开源项目添加到书签',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: xc.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '在时间线上看到感兴趣的项目，点击心形按钮即可保存到这里，方便随时离线查阅。',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: xc.textSecondary,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            return ListView.builder(
              padding: EdgeInsets.only(
                top: topInset + 84,
                bottom: 100,
              ),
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
            );
          },
        ),
        Positioned(
          top: topInset + 8,
          left: 14,
          right: 14,
          child: GlassPanel(
            blur: 20,
            borderRadius: BorderRadius.circular(24),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            child: AnimatedBuilder(
              animation: bookmarkService,
              builder: (context, _) {
                return Row(
                  children: [
                    Text(
                      '书签',
                      style: TextStyle(
                        color: xc.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: XTheme.blue.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${bookmarkService.items.length} 个收藏',
                        style: const TextStyle(
                          color: XTheme.blue,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
