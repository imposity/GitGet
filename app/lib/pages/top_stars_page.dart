import 'package:flutter/material.dart';

import '../models/repo_item.dart';
import '../services/bookmark_service.dart';
import '../services/repo_service.dart';
import '../services/settings_service.dart';
import '../services/translation_service.dart';
import '../theme/x_theme.dart';
import '../widgets/large_title_bar.dart';
import '../widgets/ranked_repo_tile.dart';
import '../widgets/skeleton.dart';

/// GitHub Star 总榜: the 100 most-starred repositories, highest first.
class TopStarsPage extends StatefulWidget {
  final RepoService repoService;
  final BookmarkService bookmarkService;
  final TranslationService translationService;
  final SettingsService settingsService;

  const TopStarsPage({
    super.key,
    required this.repoService,
    required this.bookmarkService,
    required this.translationService,
    required this.settingsService,
  });

  @override
  State<TopStarsPage> createState() => _TopStarsPageState();
}

class _TopStarsPageState extends State<TopStarsPage> {
  List<RepoItem> _items = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (!forceRefresh) {
      setState(() => _loading = true);
    }
    final items = await widget.repoService.fetchTopStarred(
      forceRefresh: forceRefresh,
    );
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final xc = XColors(Theme.of(context).brightness == Brightness.dark);
    final topInset = MediaQuery.paddingOf(context).top;

    return RefreshIndicator(
      color: xc.accent,
      backgroundColor: xc.cell,
      edgeOffset: topInset + 52,
      displacement: 26,
      onRefresh: () => _load(forceRefresh: true),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          const LargeTitleBar(),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    'Star 总榜',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: xc.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '按 Star 数从高到低',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: xc.textSecondary,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'Top 100',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: xc.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_loading)
            const SliverToBoxAdapter(child: RepoFeedSkeleton(count: 3))
          else if (_items.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.only(top: 60),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.cloud_off_rounded,
                      size: 34,
                      color: xc.textTertiary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '排行加载失败',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: xc.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '请检查网络后重试',
                      style: TextStyle(fontSize: 13.5, color: xc.textSecondary),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _load,
                      style: FilledButton.styleFrom(
                        backgroundColor: xc.accent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('重试'),
                    ),
                  ],
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 128),
              sliver: SliverList.builder(
                itemCount: _items.length,
                itemBuilder: (context, index) {
                  final isFirst = index == 0;
                  final isLast = index == _items.length - 1;
                  return Container(
                    decoration: BoxDecoration(
                      color: xc.cell,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(isFirst ? 22 : 0),
                        bottom: Radius.circular(isLast ? 22 : 0),
                      ),
                    ),
                    child: Column(
                      children: [
                        RankedRepoTile(
                          item: _items[index],
                          rank: index + 1,
                          repoService: widget.repoService,
                          bookmarkService: widget.bookmarkService,
                          translationService: widget.translationService,
                          settingsService: widget.settingsService,
                        ),
                        if (!isLast)
                          Divider(
                            height: 0.5,
                            thickness: 0.5,
                            indent: 50,
                            color: xc.separator,
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
