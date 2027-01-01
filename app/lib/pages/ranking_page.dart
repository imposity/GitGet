import 'package:flutter/material.dart';

import '../models/repo_item.dart';
import '../services/bookmark_service.dart';
import '../services/repo_service.dart';
import '../services/settings_service.dart';
import '../services/translation_service.dart';
import '../theme/x_theme.dart';
import '../widgets/glass_widgets.dart';
import '../widgets/large_title_bar.dart';
import '../widgets/ranked_repo_tile.dart';
import '../widgets/skeleton.dart';

class RankingPage extends StatefulWidget {
  final RepoService repoService;
  final BookmarkService bookmarkService;
  final TranslationService translationService;
  final SettingsService settingsService;

  const RankingPage({
    super.key,
    required this.repoService,
    required this.bookmarkService,
    required this.translationService,
    required this.settingsService,
  });

  @override
  State<RankingPage> createState() => _RankingPageState();
}

class _RankingPageState extends State<RankingPage> {
  String _period = 'daily';
  bool _loading = true;
  TrendingFeed? _feed;

  @override
  void initState() {
    super.initState();
    _loadPeriod('daily');
  }

  Future<void> _loadPeriod(String period, {bool forceRefresh = false}) async {
    setState(() {
      _period = period;
      _loading = true;
    });
    final feed = await widget.repoService.fetchTrending(
      period: period,
      forceRefresh: forceRefresh,
    );
    if (!mounted) return;
    setState(() {
      _feed = feed;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final xc = XColors(Theme.of(context).brightness == Brightness.dark);
    final items = _feed?.items ?? const <RepoItem>[];
    final topInset = MediaQuery.paddingOf(context).top;

    return RefreshIndicator(
      color: xc.accent,
      backgroundColor: xc.cell,
      edgeOffset: topInset + 52,
      displacement: 26,
      onRefresh: () => _loadPeriod(_period, forceRefresh: true),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          const LargeTitleBar(),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
              child: _buildSegmented(xc),
            ),
          ),
          if (_loading)
            const SliverToBoxAdapter(child: RepoFeedSkeleton(count: 2))
          else if (items.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.only(top: 70),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Text(
                    '暂无榜单数据，下拉刷新重试',
                    style: TextStyle(fontSize: 15, color: xc.textSecondary),
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.only(bottom: 128),
              sliver: SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SurfaceCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0; i < items.length; i++) ...[
                          if (i > 0)
                            Divider(
                              height: 0.5,
                              thickness: 0.5,
                              indent: 50,
                              color: xc.separator,
                            ),
                          RankedRepoTile(
                            item: items[i],
                            rank: i + 1,
                            repoService: widget.repoService,
                            bookmarkService: widget.bookmarkService,
                            translationService: widget.translationService,
                            settingsService: widget.settingsService,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSegmented(XColors xc) {
    const options = [
      ('daily', '今日'),
      ('weekly', '本周'),
      ('monthly', '本月'),
    ];
    return Container(
      height: 36,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: xc.fill,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          for (final (value, label) in options)
            Expanded(
              child: GestureDetector(
                onTap: () {
                  if (_period == value) return;
                  _loadPeriod(value);
                },
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.center,
                  decoration: _period == value
                      ? BoxDecoration(
                          color: xc.isDark
                              ? const Color(0xFF636366)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: xc.isDark
                              ? null
                              : [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.08),
                                    blurRadius: 6,
                                    offset: const Offset(0, 1),
                                  ),
                                ],
                        )
                      : null,
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          _period == value ? FontWeight.w600 : FontWeight.w500,
                      color:
                          _period == value ? xc.textPrimary : xc.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
