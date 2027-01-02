import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/repo_item.dart';
import '../services/translation_service.dart';
import '../theme/x_theme.dart';
import '../utils/image_url_helper.dart';
import 'glass_widgets.dart';
import 'smart_image.dart';
import 'translatable_text.dart';

Color? parseOptionalHexColor(String? hex) {
  if (hex == null) return null;
  final cleaned = hex.replaceAll('#', '').trim();
  if (cleaned.length != 6) return null;
  final value = int.tryParse(cleaned, radix: 16);
  return value == null ? null : Color(0xFF000000 | value);
}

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

/// Apple-style feed card: solid surface, soft shadow, clear typographic
/// hierarchy (headline name → body description → caption metrics).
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
    // List cards only use the local WebP cover; repos without one fall back to
    // the quote card instead of fetching a slow remote image.
    final coverCandidates =
        ImageUrlHelper.coverCandidates(item, localOnly: true);
    final avatarCandidates = ImageUrlHelper.avatarCandidates(item);
    final avatarPx = (40 * MediaQuery.of(context).devicePixelRatio).ceil();
    final coverTint = parseOptionalHexColor(item.coverColor);
    final hasImage = coverCandidates.isNotEmpty;
    final avatarFallback = Container(
      color: xc.fill,
      alignment: Alignment.center,
      child: Icon(Icons.code_rounded, size: 18, color: xc.textSecondary),
    );

    return SurfaceCard(
      onTap: onTap,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipOval(
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: SmartImage(
                    urls: avatarCandidates,
                    fit: BoxFit.cover,
                    memCacheWidth: avatarPx,
                    memCacheHeight: avatarPx,
                    placeholder: avatarFallback,
                    errorWidget: avatarFallback,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        height: 22 / 17,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.25,
                        color: xc.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '@${item.owner}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        height: 18 / 13,
                        color: xc.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (item.starsPeriod > 0) ...[
                const SizedBox(width: 8),
                Icon(
                  Icons.arrow_upward_rounded,
                  size: 12,
                  color: xc.green,
                ),
                const SizedBox(width: 1),
                Text(
                  '${item.starsPeriod}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: xc.green,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          TranslatableText(
            id: item.id,
            originalText: item.description,
            pretranslatedText: item.descriptionZh,
            translationService: translationService,
            maxLines: 4,
            suffixTags: '#${item.category}  #${item.language}',
            style: TextStyle(
              fontSize: 15,
              height: 1.42,
              letterSpacing: -0.1,
              color: xc.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          if (hasImage)
            _buildMediaBox(xc, langColor, coverCandidates, coverTint)
          else
            _buildQuoteRepoCard(xc, langColor),
          const SizedBox(height: 10),
          Row(
            children: [
              _metric(xc, Icons.star_rounded, item.formattedStars, xc.orange),
              const SizedBox(width: 16),
              _metric(
                xc,
                Icons.call_split_rounded,
                _formatCount(item.forks),
                xc.textSecondary,
              ),
              const Spacer(),
              _iconAction(
                icon: isBookmarked
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: isBookmarked ? xc.red : xc.textSecondary,
                semanticLabel: isBookmarked ? '取消收藏' : '收藏',
                onTap: onBookmarkTap,
              ),
              const SizedBox(width: 2),
              _iconAction(
                icon: Icons.ios_share_rounded,
                color: xc.textSecondary,
                semanticLabel: '复制 clone 命令',
                onTap: () async {
                  await Clipboard.setData(
                    ClipboardData(text: 'git clone ${item.url}.git'),
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        behavior: SnackBarBehavior.floating,
                        backgroundColor: xc.cell,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        content: Text(
                          '已复制 git clone 命令',
                          style: TextStyle(color: xc.textPrimary),
                        ),
                        duration: const Duration(seconds: 1),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMediaBox(
    XColors xc,
    Color langColor,
    List<String> imageUrls,
    Color? coverTint,
  ) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: xc.hairline, width: 0.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: LayoutBuilder(
          builder: (layoutContext, constraints) {
            final dpr = MediaQuery.of(layoutContext).devicePixelRatio;
            final px = (constraints.maxWidth * dpr).ceil().clamp(160, 720);
            return SmartImage(
              urls: imageUrls,
              fit: BoxFit.cover,
              memCacheWidth: px,
              placeholder: _coverPlaceholder(xc, coverTint),
              errorWidget: _buildQuoteRepoCard(xc, langColor),
            );
          },
        ),
      ),
    );
  }

  /// Zero-byte placeholder: a soft gradient derived from the cover's average
  /// color when the scraper provided one, otherwise the neutral fill.
  Widget _coverPlaceholder(XColors xc, Color? tint) {
    if (tint == null) return Container(color: xc.fill);
    final dark = Color.lerp(tint, Colors.black, xc.isDark ? 0.5 : 0.22)!;
    final light = Color.lerp(tint, Colors.white, xc.isDark ? 0.04 : 0.14)!;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [light, dark],
        ),
      ),
    );
  }

  Widget _buildQuoteRepoCard(XColors xc, Color langColor) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: xc.fill.withValues(alpha: xc.isDark ? 0.55 : 0.6),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: langColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              item.fullName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.15,
                color: xc.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            item.language,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: xc.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _metric(XColors xc, IconData icon, String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: xc.textSecondary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  Widget _iconAction({
    required IconData icon,
    required Color color,
    required String semanticLabel,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, size: 19, color: color),
        ),
      ),
    );
  }

  String _formatCount(int n) {
    if (n >= 1000) {
      return '${(n / 1000).toStringAsFixed(1)}k';
    }
    return n.toString();
  }
}
