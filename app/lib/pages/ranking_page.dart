import 'package:flutter/material.dart';

import '../models/repo_item.dart';
import '../services/bookmark_service.dart';
import '../services/repo_service.dart';
import '../widgets/repo_card.dart';
import 'detail_page.dart';

class RankingPage extends StatefulWidget {
  final RepoService repoService;
  final BookmarkService bookmarkService;

  const RankingPage({
    super.key,
    required this.repoService,
    required this.bookmarkService,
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
    final items = _feed?.items ?? const <RepoItem>[];

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          '实时 Star 排行榜',
          style: TextStyle(
            color: Color(0xFF1F2328),
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Row(
              children: [
                _periodChip('daily', '日榜'),
                const SizedBox(width: 8),
                _periodChip('weekly', '周榜'),
                const SizedBox(width: 8),
                _periodChip('monthly', '月榜'),
              ],
            ),
          ),
        ),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFFFF2442)),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final item = items[index];
                final rank = index + 1;
                return _buildRankTile(item, rank);
              },
            ),
    );
  }

  Widget _periodChip(String value, String label) {
    final selected = _period == value;
    return GestureDetector(
      onTap: () => _loadPeriod(value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFFF2442) : const Color(0xFFF2F3F5),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : const Color(0xFF57606A),
          ),
        ),
      ),
    );
  }

  Widget _buildRankTile(RepoItem item, int rank) {
    final Color rankColor;
    if (rank == 1) {
      rankColor = const Color(0xFFFF9F0A);
    } else if (rank == 2) {
      rankColor = const Color(0xFF8E8E93);
    } else if (rank == 3) {
      rankColor = const Color(0xFFAC6B35);
    } else {
      rankColor = const Color(0xFFB0B7C0);
    }

    return InkWell(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => DetailPage(
              item: item,
              bookmarkService: widget.bookmarkService,
            ),
          ),
        );
      },
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 30,
              child: Text(
                '$rank',
                style: TextStyle(
                  fontSize: rank <= 3 ? 20 : 16,
                  fontWeight: FontWeight.w800,
                  color: rankColor,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.fullName,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1F2328),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Color(0xFF57606A),
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: parseHexColor(item.languageColor),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        item.language,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF6E7781),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '★ ${item.formattedStars}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1F2328),
                        ),
                      ),
                      if (item.starsPeriod > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFF2442).withOpacity(0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '+${item.starsPeriod}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFFF2442),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
