import 'dart:ui' show FontFeature;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/repo_item.dart';
import '../services/bookmark_service.dart';
import '../services/repo_service.dart';
import '../services/translation_service.dart';
import '../theme/x_theme.dart';
import '../utils/image_url_helper.dart';
import '../widgets/glass_widgets.dart';
import '../widgets/repo_card.dart' show parseHexColor;
import '../widgets/smart_image.dart';
import '../widgets/translatable_text.dart';
import 'detail_page.dart';

class RankingPage extends StatefulWidget {
  final RepoService repoService;
  final BookmarkService bookmarkService;
  final TranslationService translationService;

  const RankingPage({
    super.key,
    required this.repoService,
    required this.bookmarkService,
    required this.translationService,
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

    return RefreshIndicator(
      color: xc.accent,
      backgroundColor: xc.cell,
      onRefresh: () => _loadPeriod(_period, forceRefresh: true),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverAppBar.large(
            pinned: true,
            backgroundColor: xc.bg,
            surfaceTintColor: Colors.transparent,
            shadowColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            title: const Text('趋势'),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: _buildSegmented(xc),
            ),
          ),
          if (_loading)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.only(top: 70),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: CupertinoActivityIndicator(
                    radius: 13,
                    color: xc.textSecondary,
                  ),
                ),
              ),
            )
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
                              indent: 56,
                              color: xc.separator,
                            ),
                          _buildTrendTile(xc, items[i], i + 1),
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

  Widget _buildTrendTile(XColors xc, RepoItem item, int rank) {
    final Color rankColor;
    if (rank == 1) {
      rankColor = xc.orange;
    } else if (rank == 2) {
      rankColor = xc.textSecondary;
    } else if (rank == 3) {
      rankColor = xc.isDark ? const Color(0xFFB78A66) : const Color(0xFFAC7F5E);
    } else {
      rankColor = xc.textTertiary;
    }

    final coverCandidates = ImageUrlHelper.coverCandidates(item);
    final hasCover = coverCandidates.isNotEmpty;

    return InkWell(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => DetailPage(
              item: item,
              bookmarkService: widget.bookmarkService,
              translationService: widget.translationService,
            ),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 28,
              child: Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Text(
                  '$rank',
                  style: TextStyle(
                    fontSize: 17,
                    height: 22 / 17,
                    fontWeight: rank <= 3 ? FontWeight.w700 : FontWeight.w500,
                    color: rankColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.fullName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            height: 21 / 16,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.2,
                            color: xc.textPrimary,
                          ),
                        ),
                      ),
                      if (item.starsPeriod > 0) ...[
                        const SizedBox(width: 8),
                        Icon(
                          Icons.arrow_upward_rounded,
                          size: 11,
                          color: xc.green,
                        ),
                        const SizedBox(width: 1),
                        Text(
                          '${item.starsPeriod}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: xc.green,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  TranslatableText(
                    id: item.id,
                    originalText: item.description,
                    pretranslatedText: item.descriptionZh,
                    translationService: widget.translationService,
                    maxLines: 2,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.38,
                      color: xc.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: parseHexColor(item.languageColor),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '${item.language}  ·  ${item.formattedStars} stars',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            height: 16 / 12,
                            color: xc.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (hasCover) ...[
              const SizedBox(width: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 56,
                  height: 56,
                  child: SmartImage(
                    urls: coverCandidates,
                    fit: BoxFit.cover,
                    memCacheWidth: 168,
                    placeholder: Container(color: xc.fill),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
