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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        content: const Text('已复制 git clone 命令'),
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
    final xc = XColors(Theme.of(context).brightness == Brightness.dark);
    final item = widget.item;
    final gallery = ImageUrlHelper.gallerySlides(item);
    final avatarCandidates = ImageUrlHelper.avatarCandidates(item);
    final avatarFallback = Container(
      color: xc.surface,
      alignment: Alignment.center,
      child: Icon(Icons.code, size: 20, color: xc.textSecondary),
    );
    final topInset = MediaQuery.of(context).padding.top;

    return Scaffold(
      body: AmbientBackdrop(
        child: Stack(
          children: [
            ListView(
              padding: EdgeInsets.fromLTRB(14, topInset + 72, 14, 110),
              children: [
                GlassCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Hero(
                            tag: '${widget.heroTagPrefix}avatar_${item.id}',
                            child: ClipOval(
                              child: SizedBox(
                                width: 44,
                                height: 44,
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
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        item.name,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 16.5,
                                          fontWeight: FontWeight.w800,
                                          color: xc.textPrimary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    const Icon(
                                      Icons.verified_rounded,
                                      size: 16,
                                      color: XTheme.blue,
                                    ),
                                  ],
                                ),
                                Text(
                                  '@${item.owner}',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: xc.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ElevatedButton(
                            onPressed: _openInBrowser,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: XTheme.blue,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                            ),
                            child: const Text(
                              'GitHub',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TranslatableText(
                        id: item.id,
                        originalText: item.description,
                        pretranslatedText: item.descriptionZh,
                        translationService: widget.translationService,
                        style: TextStyle(
                          fontSize: 15.5,
                          height: 1.5,
                          color: xc.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '#${item.category}  #${item.language}',
                        style: const TextStyle(
                          color: XTheme.blue,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (gallery.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        _buildGallery(xc, gallery),
                      ],
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          _statChip(xc, '${item.stars}', 'Stars'),
                          const SizedBox(width: 8),
                          _statChip(xc, '${item.forks}', 'Forks'),
                          if (item.starsPeriod > 0) ...[
                            const SizedBox(width: 8),
                            _statChip(
                              xc,
                              '+${item.starsPeriod}',
                              'Today',
                              valueColor: XTheme.green,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                GlassCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'README 摘要',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: xc.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (item.readmeExcerpt.isNotEmpty)
                        MarkdownBody(
                          data: item.readmeExcerpt,
                          selectable: true,
                          styleSheet:
                              MarkdownStyleSheet.fromTheme(Theme.of(context))
                                  .copyWith(
                            p: TextStyle(
                              fontSize: 14,
                              height: 1.5,
                              color: xc.textPrimary,
                            ),
                            code: TextStyle(
                              backgroundColor: xc.surface,
                              color: XTheme.blue,
                              fontSize: 13,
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
                          style: TextStyle(color: xc.textSecondary),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            // Floating frosted top navigation bar
            Positioned(
              top: topInset + 8,
              left: 14,
              right: 14,
              child: GlassPanel(
                blur: 20,
                borderRadius: BorderRadius.circular(22),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  children: [
                    IconButton(
                      icon: Icon(Icons.arrow_back_ios_new_rounded,
                          size: 19, color: xc.textPrimary),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    Expanded(
                      child: Text(
                        item.fullName,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: xc.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.open_in_new_rounded,
                          size: 20, color: xc.textPrimary),
                      onPressed: _openInBrowser,
                    ),
                  ],
                ),
              ),
            ),
            // Floating frosted bottom action bar
            Positioned(
              bottom: 18,
              left: 24,
              right: 24,
              child: AnimatedBuilder(
                animation: widget.bookmarkService,
                builder: (context, _) {
                  final bookmarked =
                      widget.bookmarkService.isBookmarked(item.id);
                  return GlassPanel(
                    blur: 22,
                    borderRadius: BorderRadius.circular(28),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        TextButton.icon(
                          onPressed: () =>
                              widget.bookmarkService.toggleBookmark(item),
                          icon: Icon(
                            bookmarked
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            color: bookmarked ? XTheme.pink : xc.textPrimary,
                            size: 20,
                          ),
                          label: Text(
                            bookmarked ? '已收藏' : '收藏',
                            style: TextStyle(
                              color: bookmarked ? XTheme.pink : xc.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Container(
                          width: 1,
                          height: 20,
                          color: xc.border,
                        ),
                        TextButton.icon(
                          onPressed: _copyCloneCommand,
                          icon: Icon(
                            Icons.copy_rounded,
                            color: xc.textPrimary,
                            size: 18,
                          ),
                          label: Text(
                            '复制 Clone',
                            style: TextStyle(
                              color: xc.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statChip(
    XColors xc,
    String value,
    String label, {
    Color? valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: xc.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: xc.border, width: 0.8),
      ),
      child: RichText(
        text: TextSpan(
          children: [
            TextSpan(
              text: '$value ',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: valueColor ?? xc.textPrimary,
              ),
            ),
            TextSpan(
              text: label,
              style: TextStyle(fontSize: 12, color: xc.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGallery(XColors xc, List<List<String>> gallery) {
    return Column(
      children: [
        Container(
          height: 210,
          decoration: BoxDecoration(
            color: xc.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: xc.glassBorder, width: 1),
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
                placeholder: const Center(
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: XTheme.blue,
                  ),
                ),
                errorWidget: Center(
                  child: Icon(
                    Icons.broken_image_outlined,
                    size: 36,
                    color: xc.textSecondary,
                  ),
                ),
              );
            },
          ),
        ),
        if (gallery.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(gallery.length, (i) {
                final active = i == _currentSlide;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: active ? 16 : 6,
                  height: 6,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: active ? XTheme.blue : xc.border,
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
