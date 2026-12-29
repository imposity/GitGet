import 'package:flutter/material.dart';

import 'pages/bookmarks_page.dart';
import 'pages/discover_page.dart';
import 'pages/ranking_page.dart';
import 'services/bookmark_service.dart';
import 'services/repo_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const GitGetApp());
}

class GitGetApp extends StatefulWidget {
  const GitGetApp({super.key});

  @override
  State<GitGetApp> createState() => _GitGetAppState();
}

class _GitGetAppState extends State<GitGetApp> {
  final RepoService _repoService = RepoService();
  final BookmarkService _bookmarkService = BookmarkService();
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    _bookmarkService.init();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      DiscoverPage(
        repoService: _repoService,
        bookmarkService: _bookmarkService,
      ),
      RankingPage(
        repoService: _repoService,
        bookmarkService: _bookmarkService,
      ),
      BookmarksPage(bookmarkService: _bookmarkService),
    ];

    return MaterialApp(
      title: 'GitGet',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFFFF2442),
        scaffoldBackgroundColor: const Color(0xFFF7F8FA),
      ),
      home: Scaffold(
        body: IndexedStack(
          index: _currentIndex,
          children: pages,
        ),
        bottomNavigationBar: NavigationBar(
          backgroundColor: Colors.white,
          selectedIndex: _currentIndex,
          indicatorColor: const Color(0xFFFF2442).withOpacity(0.12),
          onDestinationSelected: (index) {
            setState(() => _currentIndex = index);
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.explore_outlined),
              selectedIcon: Icon(Icons.explore, color: Color(0xFFFF2442)),
              label: '发现',
            ),
            NavigationDestination(
              icon: Icon(Icons.local_fire_department_outlined),
              selectedIcon: Icon(
                Icons.local_fire_department,
                color: Color(0xFFFF2442),
              ),
              label: '热榜',
            ),
            NavigationDestination(
              icon: Icon(Icons.favorite_border),
              selectedIcon: Icon(Icons.favorite, color: Color(0xFFFF2442)),
              label: '收藏',
            ),
          ],
        ),
      ),
    );
  }
}
