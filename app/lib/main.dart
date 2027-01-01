import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'pages/bookmarks_page.dart';
import 'pages/discover_page.dart';
import 'pages/profile_page.dart';
import 'pages/ranking_page.dart';
import 'pages/top_stars_page.dart';
import 'services/bookmark_service.dart';
import 'services/github_service.dart';
import 'services/repo_service.dart';
import 'services/settings_service.dart';
import 'services/translation_service.dart';
import 'theme/x_theme.dart';
import 'widgets/glass_widgets.dart';
import 'widgets/interest_sheet.dart';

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
  final SettingsService _settingsService = SettingsService();
  final GithubService _githubService = GithubService();
  AppLifecycleListener? _lifecycleListener;
  int _currentIndex = 0;
  bool _onboardingShown = false;
  bool _discoverSearching = false;
  bool _bookmarksSearching = false;

  bool get _hideTabBar => _discoverSearching || _bookmarksSearching;

  @override
  void initState() {
    super.initState();
    _bookmarkService.init();
    _translationService.init();
    _settingsService.init();
    _githubService.init();
    _bookmarkService.onBookmarkChanged = (item, bookmarked) {
      unawaited(_githubService.syncBookmark(item.fullName, bookmarked));
    };
    _lifecycleListener = AppLifecycleListener(
      onResume: () => unawaited(_githubService.syncPendingNow()),
    );
  }

  @override
  void dispose() {
    _lifecycleListener?.dispose();
    super.dispose();
  }

  void _scheduleOnboardingIfNeeded(BuildContext context) {
    if (_onboardingShown) return;
    if (!_settingsService.isLoaded || _settingsService.interestsChosen) return;
    _onboardingShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      InterestSheet.show(context, _settingsService, onboarding: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return SettingsScope(
      notifier: _settingsService,
      child: AnimatedBuilder(
        animation: _settingsService,
        builder: (context, _) {
          return MaterialApp(
            title: 'GitGet',
            debugShowCheckedModeBanner: false,
            theme: XTheme.light(),
            darkTheme: XTheme.dark(),
            // Follows the system by default; can be overridden in 我的 → 外观.
            themeMode: _settingsService.themeMode,
            home: Builder(
              builder: (context) {
                _scheduleOnboardingIfNeeded(context);
                final isDark = Theme.of(context).brightness == Brightness.dark;
                final xc = XColors(isDark);
                final pages = [
                  DiscoverPage(
                    repoService: _repoService,
                    bookmarkService: _bookmarkService,
                    translationService: _translationService,
                    settingsService: _settingsService,
                    onSearchStateChanged: (active) {
                      if (_discoverSearching == active) return;
                      setState(() => _discoverSearching = active);
                    },
                  ),
                  RankingPage(
                    repoService: _repoService,
                    bookmarkService: _bookmarkService,
                    translationService: _translationService,
                    settingsService: _settingsService,
                  ),
                  TopStarsPage(
                    repoService: _repoService,
                    bookmarkService: _bookmarkService,
                    translationService: _translationService,
                    settingsService: _settingsService,
                  ),
                  BookmarksPage(
                    bookmarkService: _bookmarkService,
                    translationService: _translationService,
                    settingsService: _settingsService,
                    repoService: _repoService,
                    onSearchStateChanged: (active) {
                      if (_bookmarksSearching == active) return;
                      setState(() => _bookmarksSearching = active);
                    },
                  ),
                  ProfilePage(
                    settingsService: _settingsService,
                    translationService: _translationService,
                    repoService: _repoService,
                    githubService: _githubService,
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
                        // Slides away while the active page is searching.
                        Positioned(
                          left: 20,
                          right: 20,
                          bottom: 10,
                          child: SafeArea(
                            top: false,
                            child: IgnorePointer(
                              ignoring: _hideTabBar,
                              child: AnimatedSlide(
                                offset: _hideTabBar
                                    ? const Offset(0, 1.6)
                                    : Offset.zero,
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOutCubic,
                                child: AnimatedOpacity(
                                  opacity: _hideTabBar ? 0 : 1,
                                  duration: const Duration(milliseconds: 160),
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
                                            activeIcon:
                                                Icons.leaderboard_rounded,
                                            label: '趋势',
                                          ),
                                        ),
                                        Expanded(
                                          child: _tabItem(
                                            xc: xc,
                                            index: 2,
                                            icon: Icons.emoji_events_outlined,
                                            activeIcon:
                                                Icons.emoji_events_rounded,
                                            label: '排行',
                                          ),
                                        ),
                                        Expanded(
                                          child: _tabItem(
                                            xc: xc,
                                            index: 3,
                                            icon: Icons.bookmark_border_rounded,
                                            activeIcon: Icons.bookmark_rounded,
                                            label: '收藏',
                                          ),
                                        ),
                                        Expanded(
                                          child: _tabItem(
                                            xc: xc,
                                            index: 4,
                                            icon: Icons.person_outline_rounded,
                                            activeIcon: Icons.person_rounded,
                                            label: '我的',
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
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
