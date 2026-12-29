import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/repo_item.dart';
import '../services/translation_service.dart';
import '../theme/x_theme.dart';
import '../utils/image_url_helper.dart';
import 'glass_widgets.dart';
import 'smart_image.dart';
import 'translatable_text.dart';

Color parseHexColor(String hex, {Color fallback = XTheme.blue}) {
  final cleaned = hex.replaceAll('#', '').trim();
  if (cleaned.length == 6) {
    return Color(int.tryParse('FF$cleaned', radix: 16) ?? fallback.toARGB32());
  }
  if (cleaned.length == 8) {
    return Color(int.tryParse(cleaned, radix: 16) ?? fallback.toARGB32());
  }
  return fallback;
}

/// Frosted Glass X-style Timeline Post Card for a GitHub repository.
class RepoCard extends StatelessWidget {
  final RepoItem item;
  final bool isBookmarked;
  final VoidCallback onTap;
  final VoidCallback onBookmarkTap;
  final TranslationService? translationService;

  /// Prefix to keep Hero tags unique across tabs (Discover / Bookmarks) since
  /// all pages live in the same IndexedStack route.
  final String heroTagPrefix;

  const RepoCard({
    super.key,
    required this.item,
    required this.isBookmarked,
    required this.onTap,
    required this.onBookmarkTap,
    this.translationService,
    this.heroTagPrefix = '',
  });

  @override
  Widget build(BuildContext context) {
    final xc = XColors(Theme.of(context).brightness == Brightness.dark);
    final langColor = parseHexColor(item.languageColor);
    final coverCandidates = ImageUrlHelper.coverCandidates(item);
    final avatarCandidates = ImageUrlHelper.avatarCandidates(item);
    final hasImage = coverCandidates.isNotEmpty;
    final avatarFallback = Container(
      color: xc.surface,
      alignment: Alignment.center,
      child: Icon(Icons.code, size: 18, color: xc.textSecondary),
    );

    return GlassCard(
      onTap: onTap,
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Circular author avatar with subtle glowing ring
          Container(
            padding: const EdgeInsets.all(1.5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [
                  langColor.withValues(alpha: 0.9),
                  XTheme.blue.withValues(alpha: 0.6),
                ],
              ),
            ),
            child: Hero(
              tag: '${heroTagPrefix}avatar_${item.id}',
              child: ClipOval(
                child: SizedBox(
                  width: 38,
                  height: 38,
                  child: SmartImage(
                    urls: avatarCandidates,
                    fit: BoxFit.cover,
                    memCacheWidth: 96,
                    memCacheHeight: 96,
                    placeholder: avatarFallback,
                    errorWidget: avatarFallback,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header: repo name + verified + @owner + +★ pill
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                          color: xc.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.verified_rounded,
                        size: 15, color: XTheme.blue),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        '@${item.owner}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: xc.textSecondary,
                        ),
                      ),
                    ),
                    if (item.starsPeriod > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: XTheme.green.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: XTheme.green.withValues(alpha: 0.35),
                            width: 0.8,
                          ),
                        ),
                        child: Text(
                          '+${item.starsPeriod} ★',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: XTheme.green,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                // Description + hashtags (auto-translated with toggleable badge)
                TranslatableText(
                  id: item.id,
                  originalText: item.description,
                  pretranslatedText: item.descriptionZh,
                  translationService: translationService,
                  maxLines: 4,
                  suffixTags: '#${item.category} #${item.language}',
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.45,
                    color: xc.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                if (hasImage)
                  _buildMediaBox(xc, langColor, coverCandidates)
                else
                  _buildQuoteRepoCard(xc, langColor),
                const SizedBox(height: 10),
                // Action row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _actionPill(
                      icon: Icons.star_rounded,
                      label: item.formattedStars,
                      color: const Color(0xFFF59E0B),
                      textColor: xc.textSecondary,
                    ),
                    _actionPill(
                      icon: Icons.call_split_rounded,
                      label: _formatCount(item.forks),
                      color: xc.textSecondary,
                      textColor: xc.textSecondary,
                    ),
                    InkWell(
                      onTap: onBookmarkTap,
                      borderRadius: BorderRadius.circular(14),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isBookmarked
                              ? XTheme.pink.withValues(alpha: 0.16)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isBookmarked
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              size: 16,
                              color:
                                  isBookmarked ? XTheme.pink : xc.textSecondary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isBookmarked ? '已收藏' : '收藏',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: isBookmarked
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: isBookmarked
                                    ? XTheme.pink
                                    : xc.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () async {
                        await Clipboard.setData(
                          ClipboardData(text: 'git clone ${item.url}.git'),
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              behavior: SnackBarBehavior.floating,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              content: const Text('已复制 git clone 命令'),
                              duration: const Duration(seconds: 1),
                            ),
                          );
                        }
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Icon(
                          Icons.ios_share_rounded,
                          size: 16,
                          color: xc.textSecondary,
                        ),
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

  Widget _buildMediaBox(XColors xc, Color langColor, List<String> imageUrls) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: xc.glassBorder, width: 0.9),
      ),
      clipBehavior: Clip.antiAlias,
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: SmartImage(
          urls: imageUrls,
          fit: BoxFit.cover,
          memCacheWidth: 720,
          placeholder: Container(color: xc.surface),
          errorWidget: _buildQuoteRepoCard(xc, langColor),
        ),
      ),
    );
  }

  Widget _buildQuoteRepoCard(XColors xc, Color langColor) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            langColor.withValues(alpha: 0.16),
            xc.surface,
          ],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: xc.glassBorder, width: 0.9),
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: langColor,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: langColor.withValues(alpha: 0.6),
                  blurRadius: 8,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              item.fullName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: xc.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: xc.surface,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              item.language,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: xc.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionPill({
    required IconData icon,
    required String label,
    required Color color,
    required Color textColor,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: textColor,
          ),
        ),
      ],
    );
  }

  String _formatCount(int n) {
    if (n >= 1000) {
      return '${(n / 1000).toStringAsFixed(1)}k';
    }
    return n.toString();
  }
}
