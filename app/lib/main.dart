import 'package:flutter/material.dart';

import 'pages/bookmarks_page.dart';
import 'pages/discover_page.dart';
import 'pages/ranking_page.dart';
import 'services/bookmark_service.dart';
import 'services/repo_service.dart';
import 'services/translation_service.dart';
import 'theme/x_theme.dart';
import 'widgets/glass_widgets.dart';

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
  final TranslationService _translationService = TranslationService();
  int _currentIndex = 0;
  bool _isDark = true;

  @override
  void initState() {
    super.initState();
    _bookmarkService.init();
    _translationService.init();
  }

  @override
  Widget build(BuildContext context) {
    final xc = XColors(_isDark);
    final pages = [
      DiscoverPage(
        repoService: _repoService,
        bookmarkService: _bookmarkService,
        translationService: _translationService,
        onToggleTheme: () => setState(() => _isDark = !_isDark),
      ),
      RankingPage(
        repoService: _repoService,
        bookmarkService: _bookmarkService,
        translationService: _translationService,
      ),
      BookmarksPage(
        bookmarkService: _bookmarkService,
        translationService: _translationService,
      ),
    ];

    return MaterialApp(
      title: 'GitGet',
      debugShowCheckedModeBanner: false,
      theme: XTheme.light(),
      darkTheme: XTheme.dark(),
      themeMode: _isDark ? ThemeMode.dark : ThemeMode.light,
      home: Scaffold(
        extendBody: true,
        body: AmbientBackdrop(
          child: Stack(
            children: [
              IndexedStack(
                index: _currentIndex,
                children: pages,
              ),
              Positioned(
                bottom: 18,
                left: 44,
                right: 44,
                child: GlassPanel(
                  blur: 22,
                  borderRadius: BorderRadius.circular(32),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _navItem(
                        xc: xc,
                        index: 0,
                        icon: Icons.home_outlined,
                        activeIcon: Icons.home_rounded,
                      ),
                      _navItem(
                        xc: xc,
                        index: 1,
                        icon: Icons.local_fire_department_outlined,
                        activeIcon: Icons.local_fire_department_rounded,
                      ),
                      _navItem(
                        xc: xc,
                        index: 2,
                        icon: Icons.bookmark_border_rounded,
                        activeIcon: Icons.bookmark_rounded,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navItem({
    required XColors xc,
    required int index,
    required IconData icon,
    required IconData activeIcon,
  }) {
    final active = _currentIndex == index;
    return GestureDetector(
      onTap: () => setState(() => _currentIndex = index),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          color:
              active ? XTheme.blue.withValues(alpha: 0.20) : Colors.transparent,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Icon(
          active ? activeIcon : icon,
          size: 24,
          color: active ? XTheme.blue : xc.textSecondary,
        ),
      ),
    );
  }
}
