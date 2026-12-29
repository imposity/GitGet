import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';

import '../services/bookmark_service.dart';
import '../widgets/repo_card.dart';
import 'detail_page.dart';

class BookmarksPage extends StatelessWidget {
  final BookmarkService bookmarkService;

  const BookmarksPage({
    super.key,
    required this.bookmarkService,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          '我的灵感收藏夹',
          style: TextStyle(
            color: Color(0xFF1F2328),
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: AnimatedBuilder(
        animation: bookmarkService,
        builder: (context, _) {
          final items = bookmarkService.items;
          if (items.isEmpty) {
            return const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.favorite_border,
                    size: 52,
                    color: Color(0xFFD0D7DE),
                  ),
                  SizedBox(height: 12),
                  Text(
                    '还没有收藏任何项目',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF57606A),
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    '在首页刷到喜欢的开源项目点小红心即可保存',
                    style: TextStyle(fontSize: 12.5, color: Color(0xFF8C959F)),
                  ),
                ],
              ),
            );
          }

          return MasonryGridView.count(
            padding: const EdgeInsets.all(10),
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              return RepoCard(
                item: item,
                isBookmarked: true,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => DetailPage(
                        item: item,
                        bookmarkService: bookmarkService,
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
    );
  }
}
