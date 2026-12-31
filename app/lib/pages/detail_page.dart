import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/repo_item.dart';
import '../services/bookmark_service.dart';
import '../services/translation_service.dart';
import '../theme/x_theme.dart';
import '../utils/image_url_helper.dart';
import '../widgets/glass_widgets.dart';
import '../widgets/smart_image.dart';
import '../widgets/translatable_text.dart';

class DetailPage extends StatefulWidget {
  final RepoItem item;
  final BookmarkService bookmarkService;
  final TranslationService? translationService;
  final String heroTagPrefix;

  const DetailPage({
    super.key,
    required this.item,
    required this.bookmarkService,
    this.translationService,
    this.heroTagPrefix = '',
  });

  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  int _currentSlide = 0;

  Future<void> _copyCloneCommand() async {
    await Clipboard.setData(
      ClipboardData(text: 'git clone ${widget.item.url}.git'),
    );
    if (!mounted) return;
    final xc = XColors(Theme.of(context).brightness == Brightness.dark);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: xc.cell,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          content: Text(
            '已复制 git clone 命令',
            style: TextStyle(color: xc.textPrimary),
          ),
        ),
      );
  }

  Future<void> _openInBrowser() async {
    final uri = Uri.parse(widget.item.url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final xc = XColors(isDark);
    final item = widget.item;
    final gallery = ImageUrlHelper.gallerySlides(item);
    final avatarCandidates = ImageUrlHelper.avatarCandidates(item);
    final avatarFallback = Container(
      color: xc.fill,
      alignment: Alignment.center,
      child: Icon(Icons.code_rounded, size: 20, color: xc.textSecondary),
    );
    final topInset = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: xc.bg,
      body: Stack(
        children: [
          ListView(
            padding: EdgeInsets.fromLTRB(16, topInset + 66, 16, 124),
            children: [
              // Summary card
              SurfaceCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Hero(
                          tag: '${widget.heroTagPrefix}avatar_${item.id}',
                          child: ClipOval(
                            child: SizedBox(
                              width: 52,
                              height: 52,
                              child: SmartImage(
                                urls: avatarCandidates,
                                fit: BoxFit.cover,
                                memCacheWidth: 112,
                                memCacheHeight: 112,
                                placeholder: avatarFallback,
                                errorWidget: avatarFallback,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 20,
                                  height: 25 / 20,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.35,
                                  color: xc.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '@${item.owner}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: xc.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TranslatableText(
                      id: item.id,
                      originalText: item.description,
                      pretranslatedText: item.descriptionZh,
                      translationService: widget.translationService,
                      style: TextStyle(
                        fontSize: 16,
                        height: 1.45,
                        letterSpacing: -0.1,
                        color: xc.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Text(
                          '#${item.category}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: xc.accent,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '#${item.language}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: xc.accent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _statTile(
                            xc,
                            item.stars >= 1000
                                ? '${(item.stars / 1000).toStringAsFixed(1)}k'
                                : '${item.stars}',
                            'Stars',
                            color: xc.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _statTile(
                            xc,
                            item.forks >= 1000
                                ? '${(item.forks / 1000).toStringAsFixed(1)}k'
                                : '${item.forks}',
                            'Forks',
                            color: xc.textPrimary,
                          ),
                        ),
                        if (item.starsPeriod > 0) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: _statTile(
                              xc,
                              '+${item.starsPeriod}',
                              '今日新增',
                              color: xc.green,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton(
                        onPressed: _openInBrowser,
                        style: FilledButton.styleFrom(
                          backgroundColor: xc.accent,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '在 GitHub 打开',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            SizedBox(width: 6),
                            Icon(Icons.open_in_new_rounded, size: 17),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (gallery.isNotEmpty) ...[
                const SizedBox(height: 12),
                SurfaceCard(
                  padding: const EdgeInsets.all(12),
                  child: _buildGallery(xc, gallery),
                ),
              ],
              const SizedBox(height: 12),
              SurfaceCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'README',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                        color: xc.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (item.readmeExcerpt.isNotEmpty)
                      MarkdownBody(
                        data: item.readmeExcerpt,
                        selectable: true,
                        styleSheet:
                            MarkdownStyleSheet.fromTheme(Theme.of(context))
                                .copyWith(
                          p: TextStyle(
                            fontSize: 15,
                            height: 1.5,
                            color: xc.textPrimary,
                          ),
                          h1: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                            color: xc.textPrimary,
                          ),
                          h2: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: xc.textPrimary,
                          ),
                          h3: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: xc.textPrimary,
                          ),
                          code: TextStyle(
                            backgroundColor: xc.fill,
                            color: xc.accent,
                            fontSize: 13,
                          ),
                          a: TextStyle(
                            color: xc.accent,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        onTapLink: (_, href, __) {
                          if (href != null) {
                            launchUrl(
                              Uri.parse(href),
                              mode: LaunchMode.externalApplication,
                            );
                          }
                        },
                      )
                    else
                      Text(
                        '暂无 README 内容，可点击上方按钮前往 GitHub 查看完整文档。',
                        style: TextStyle(fontSize: 15, color: xc.textSecondary),
                      ),
                  ],
                ),
              ),
            ],
          ),
          // Floating translucent top navigation bar (functional layer).
          Positioned(
            top: topInset + 6,
            left: 14,
            right: 14,
            child: GlassPanel(
              borderRadius: BorderRadius.circular(22),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Row(
                children: [
                  IconButton(
                    tooltip: '返回',
                    icon: Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 18,
                      color: xc.textPrimary,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: Text(
                      item.fullName,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                        color: xc.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '在 GitHub 打开',
                    icon: Icon(
                      Icons.open_in_new_rounded,
                      size: 19,
                      color: xc.textPrimary,
                    ),
                    onPressed: _openInBrowser,
                  ),
                ],
              ),
            ),
          ),
          // Floating translucent bottom action bar (functional layer).
          Positioned(
            bottom: 16,
            left: 20,
            right: 20,
            child: SafeArea(
              top: false,
              child: AnimatedBuilder(
                animation: widget.bookmarkService,
                builder: (context, _) {
                  final bookmarked =
                      widget.bookmarkService.isBookmarked(item.id);
                  return GlassPanel(
                    borderRadius: BorderRadius.circular(28),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _barAction(
                            icon: bookmarked
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            label: bookmarked ? '已收藏' : '收藏',
                            color: bookmarked ? xc.red : xc.textPrimary,
                            onTap: () =>
                                widget.bookmarkService.toggleBookmark(item),
                          ),
                        ),
                        Container(
                          width: 0.5,
                          height: 22,
                          color: xc.separator,
                        ),
                        Expanded(
                          child: _barAction(
                            icon: Icons.copy_rounded,
                            label: '复制 Clone',
                            color: xc.textPrimary,
                            onTap: _copyCloneCommand,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _barAction({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        height: 44,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 19, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statTile(
    XColors xc,
    String value,
    String label, {
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: xc.fill.withValues(alpha: xc.isDark ? 0.55 : 0.65),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 17,
              height: 22 / 17,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              height: 16 / 12,
              color: xc.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGallery(XColors xc, List<List<String>> gallery) {
    return Column(
      children: [
        Container(
          height: 210,
          decoration: BoxDecoration(
            color: xc.fill.withValues(alpha: xc.isDark ? 0.4 : 0.5),
            borderRadius: BorderRadius.circular(14),
          ),
          clipBehavior: Clip.antiAlias,
          child: PageView.builder(
            itemCount: gallery.length,
            onPageChanged: (i) => setState(() => _currentSlide = i),
            itemBuilder: (context, index) {
              return SmartImage(
                urls: gallery[index],
                fit: BoxFit.contain,
                memCacheWidth: 1080,
                placeholder: Center(
                  child: CupertinoActivityIndicator(
                    radius: 11,
                    color: xc.textSecondary,
                  ),
                ),
                errorWidget: Center(
                  child: Icon(
                    Icons.broken_image_outlined,
                    size: 34,
                    color: xc.textTertiary,
                  ),
                ),
              );
            },
          ),
        ),
        if (gallery.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(gallery.length, (i) {
                final active = i == _currentSlide;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  width: active ? 18 : 6,
                  height: 6,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: active ? xc.accent : xc.textTertiary,
                    borderRadius: BorderRadius.circular(3),
                  ),
                );
              }),
            ),
          ),
      ],
    );
  }
}
