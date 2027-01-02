import 'package:flutter/material.dart';

import '../models/repo_item.dart';
import '../pages/detail_page.dart';
import '../services/bookmark_service.dart';
import '../services/repo_service.dart';
import '../services/settings_service.dart';
import '../services/translation_service.dart';
import '../theme/x_theme.dart';
import '../utils/image_url_helper.dart';
import 'repo_card.dart' show parseHexColor;
import 'smart_image.dart';
import 'translatable_text.dart';

/// Compact ranked row used by the 趋势 (trending) list and the Star 总榜 page.
class RankedRepoTile extends StatelessWidget {
  final RepoItem item;
  final int rank;
  final RepoService repoService;
  final BookmarkService bookmarkService;
  final TranslationService translationService;
  final SettingsService settingsService;

  const RankedRepoTile({
    super.key,
    required this.item,
    required this.rank,
    required this.repoService,
    required this.bookmarkService,
    required this.translationService,
    required this.settingsService,
  });

  @override
  Widget build(BuildContext context) {
    final xc = XColors(Theme.of(context).brightness == Brightness.dark);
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
    final thumbPx = (56 * MediaQuery.of(context).devicePixelRatio).ceil();

    return InkWell(
      onTap: () {
        settingsService.markRead(item.id);
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => DetailPage(
              item: item,
              bookmarkService: bookmarkService,
              translationService: translationService,
              repoService: repoService,
              settingsService: settingsService,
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
              width: 34,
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
                    translationService: translationService,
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
                    memCacheWidth: thumbPx,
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
