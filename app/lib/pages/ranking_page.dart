import 'package:flutter/material.dart';

import '../models/repo_item.dart';
import '../services/bookmark_service.dart';
import '../services/repo_service.dart';
import '../services/translation_service.dart';
import '../theme/x_theme.dart';
import '../widgets/glass_widgets.dart';
import '../widgets/repo_card.dart';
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

  Future<void> _loadPeriod(String period) async {
    setState(() {
      _period = period;
      _loading = true;
    });
    final feed = await widget.repoService.fetchTrending(period: period);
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
    final topInset = MediaQuery.of(context).padding.top;

    return Stack(
      children: [
        _loading
            ? const Center(
                child: CircularProgressIndicator(color: XTheme.blue),
              )
            : ListView.builder(
                padding: EdgeInsets.only(
                  top: topInset + 108,
                  bottom: 100,
                ),
                itemCount: items.length,
                itemBuilder: (context, index) {
                  return _buildTrendTile(xc, items[index], index + 1);
                },
              ),
        Positioned(
          top: topInset + 8,
          left: 14,
          right: 14,
          child: GlassPanel(
            blur: 20,
            borderRadius: BorderRadius.circular(24),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '趋势榜',
                  style: TextStyle(
                    color: xc.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _periodPill(xc, 'daily', '今日热榜'),
                    const SizedBox(width: 8),
                    _periodPill(xc, 'weekly', '本周热榜'),
                    const SizedBox(width: 8),
                    _periodPill(xc, 'monthly', '本月热榜'),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _periodPill(XColors xc, String value, String label) {
    final active = _period == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => _loadPeriod(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: active ? XTheme.blue : xc.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: active ? XTheme.blue : xc.border,
              width: 0.8,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? Colors.white : xc.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTrendTile(XColors xc, RepoItem item, int rank) {
    final Color rankColor;
    if (rank == 1) {
      rankColor = const Color(0xFFFBBF24);
    } else if (rank == 2) {
      rankColor = const Color(0xFF94A3B8);
    } else if (rank == 3) {
      rankColor = const Color(0xFFD97706);
    } else {
      rankColor = xc.textSecondary;
    }

    return GlassCard(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      padding: const EdgeInsets.all(14),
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
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: rank <= 3 ? rankColor.withValues(alpha: 0.18) : xc.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color:
                    rank <= 3 ? rankColor.withValues(alpha: 0.45) : xc.border,
                width: 0.8,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              '$rank',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: rankColor,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '${item.category} · Trending',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: xc.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const Spacer(),
                    if (item.starsPeriod > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: XTheme.green.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '+${item.starsPeriod} ★',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: XTheme.green,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  item.fullName,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: xc.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                TranslatableText(
                  id: item.id,
                  originalText: item.description,
                  pretranslatedText: item.descriptionZh,
                  translationService: widget.translationService,
                  maxLines: 2,
                  style: TextStyle(
                    fontSize: 13,
                    color: xc.textSecondary,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: parseHexColor(item.languageColor),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${item.language}  ·  ${item.formattedStars} Stars',
                      style: TextStyle(
                        fontSize: 12,
                        color: xc.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
