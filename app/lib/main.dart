import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

  @override
  void initState() {
    super.initState();
    _bookmarkService.init();
    _translationService.init();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GitGet',
      debugShowCheckedModeBanner: false,
      theme: XTheme.light(),
      darkTheme: XTheme.dark(),
      // Follow the system appearance, like a native iOS app.
      themeMode: ThemeMode.system,
      home: Builder(
        builder: (context) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final xc = XColors(isDark);
          final pages = [
            DiscoverPage(
              repoService: _repoService,
              bookmarkService: _bookmarkService,
              translationService: _translationService,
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

          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: (isDark
                    ? SystemUiOverlayStyle.light
                    : SystemUiOverlayStyle.dark)
                .copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: xc.bg,
            ),
            child: Scaffold(
              backgroundColor: xc.bg,
              extendBody: true,
              body: Stack(
                children: [
                  IndexedStack(
                    index: _currentIndex,
                    children: pages,
                  ),
                  // Floating translucent tab bar (functional layer only).
                  Positioned(
                    left: 20,
                    right: 20,
                    bottom: 10,
                    child: SafeArea(
                      top: false,
                      child: GlassPanel(
                        borderRadius: BorderRadius.circular(28),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 6,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _tabItem(
                                xc: xc,
                                index: 0,
                                icon: Icons.explore_outlined,
                                activeIcon: Icons.explore,
                                label: '发现',
                              ),
                            ),
                            Expanded(
                              child: _tabItem(
                                xc: xc,
                                index: 1,
                                icon: Icons.leaderboard_outlined,
                                activeIcon: Icons.leaderboard_rounded,
                                label: '趋势',
                              ),
                            ),
                            Expanded(
                              child: _tabItem(
                                xc: xc,
                                index: 2,
                                icon: Icons.bookmark_border_rounded,
                                activeIcon: Icons.bookmark_rounded,
                                label: '收藏',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _tabItem({
    required XColors xc,
    required int index,
    required IconData icon,
    required IconData activeIcon,
    required String label,
  }) {
    final active = _currentIndex == index;
    final color = active ? xc.accent : xc.textSecondary;
    return Semantics(
      button: true,
      selected: active,
      label: label,
      child: GestureDetector(
        onTap: () => setState(() => _currentIndex = index),
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          height: 50,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(active ? activeIcon : icon, size: 24, color: color),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  height: 13 / 10.5,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
