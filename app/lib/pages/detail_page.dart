import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/repo_item.dart';
import '../services/bookmark_service.dart';
import '../services/repo_service.dart';
import '../services/settings_service.dart';
import '../services/translation_service.dart';
import '../theme/x_theme.dart';
import '../utils/image_url_helper.dart';
import '../utils/readme_translator.dart';
import '../widgets/glass_widgets.dart';
import '../widgets/share_poster.dart';
import '../widgets/smart_image.dart';
import '../widgets/translatable_text.dart';

class DetailPage extends StatefulWidget {
  final RepoItem item;
  final BookmarkService bookmarkService;
  final TranslationService? translationService;
  final RepoService? repoService;
  final SettingsService? settingsService;
  final String heroTagPrefix;

  const DetailPage({
    super.key,
    required this.item,
    required this.bookmarkService,
    this.translationService,
    this.repoService,
    this.settingsService,
    this.heroTagPrefix = '',
  });

  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  int _currentSlide = 0;
  String? _readmeZh;
  bool _readmeTranslating = false;
  bool _showOriginalReadme = false;
  String? _fullReadme;
  bool _loadingFullReadme = false;
  String? _excerpt;
  bool _loadingExcerpt = false;
  RepoDetails? _details;

  RepoItem get _item => widget.item;

  @override
  void initState() {
    super.initState();
    _showOriginalReadme = widget.settingsService?.preferOriginal ?? false;
    widget.settingsService?.markRead(_item.id);
    _initReadme();
    _loadDetails();
  }

  void _initReadme() {
    final inline = _item.readmeExcerpt.trim();
    if (inline.isNotEmpty) {
      _applyReadmeExcerpt(inline, _item.readmeZh);
      return;
    }
    _loadExcerpt();
  }

  /// New feed JSON omits README text; fetch it from the CDN on demand and fall
  /// back to the GitHub API when the file is missing.
  Future<void> _loadExcerpt() async {
    final service = widget.repoService;
    if (service == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadFullReadme());
      return;
    }
    _loadingExcerpt = true;
    final result = await service.fetchReadmeExcerpt(_item);
    if (!mounted) return;
    final excerpt = result?.excerpt.trim() ?? '';
    if (excerpt.isEmpty) {
      setState(() => _loadingExcerpt = false);
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadFullReadme());
      return;
    }
    setState(() {
      _excerpt = excerpt;
      _loadingExcerpt = false;
    });
    _applyReadmeExcerpt(excerpt, result?.zh);
  }

  void _applyReadmeExcerpt(String excerpt, String? pre) {
    final preTrim = pre?.trim();
    if (preTrim != null &&
        preTrim.isNotEmpty &&
        !TranslationService.isMostlyChinese(excerpt)) {
      _readmeZh = preTrim;
      return;
    }
    _beginReadmeTranslation(
      widget.translationService,
      'readme_${_item.id}',
      excerpt,
    );
  }

  void _beginReadmeTranslation(
    TranslationService? service,
    String cacheId,
    String readme, {
    bool notify = false,
  }) {
    if (service == null) return;
    final trimmed = readme.trim();
    if (trimmed.isEmpty) return;
    final cached = service.getTranslated(cacheId, trimmed);
    if (cached != null && cached.isNotEmpty) {
      if (notify) {
        setState(() {
          _readmeZh = cached;
          _readmeTranslating = false;
        });
      } else {
        _readmeZh = cached;
      }
      return;
    }
    if (TranslationService.isMostlyChinese(trimmed)) {
      if (notify) {
        setState(() {
          _readmeZh = null;
          _readmeTranslating = false;
        });
      }
      return;
    }
    if (notify) {
      setState(() {
        _readmeZh = null;
        _readmeTranslating = true;
      });
    } else {
      _readmeTranslating = true;
    }
    _translateReadme(service, cacheId, trimmed);
  }

  Future<void> _translateReadme(
    TranslationService service,
    String cacheId,
    String readme,
  ) async {
    final protected = ReadmeTranslator.protect(readme);
    final raw = protected.encoded.trim().isEmpty
        ? null
        : await service.translateText(protected.encoded);
    if (!mounted) return;
    String? restored;
    if (raw != null) {
      restored = ReadmeTranslator.restore(raw, protected.tokens);
      if (restored != null) {
        final trimmed = restored.trim();
        if (trimmed.isEmpty || trimmed == readme) restored = null;
      }
    }
    setState(() {
      _readmeTranslating = false;
      if (restored != null) {
        _readmeZh = restored;
        _showOriginalReadme = false;
      }
    });
    if (restored != null) {
      await service.cacheTranslation(cacheId, readme, restored);
    }
  }

  Future<void> _loadDetails() async {
    final service = widget.repoService;
    if (service == null) return;
    final details = await service.fetchRepoDetails(_item.fullName);
    if (!mounted || details == null) return;
    setState(() => _details = details);
  }

  Future<void> _loadFullReadme() async {
    if (_loadingFullReadme || _fullReadme != null) return;
    final service = widget.repoService;
    if (service == null) return;
    setState(() => _loadingFullReadme = true);
    final text = await service.fetchRepoReadme(_item.fullName);
    if (!mounted) return;
    if (text == null || text.trim().isEmpty) {
      setState(() => _loadingFullReadme = false);
      return;
    }
    setState(() {
      _fullReadme = text;
      _loadingFullReadme = false;
    });
    _beginReadmeTranslation(
      widget.translationService,
      'readme_full_${_item.id}',
      text,
      notify: true,
    );
  }

  Future<void> _copyCloneCommand() async {
    await Clipboard.setData(
      ClipboardData(text: 'git clone ${_item.url}.git'),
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
    final uri = Uri.parse(_item.url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final xc = XColors(isDark);
    final item = _item;
    final gallery = ImageUrlHelper.gallerySlides(item);
    final avatarCandidates = ImageUrlHelper.avatarCandidates(item);
    final avatarPx = (52 * MediaQuery.of(context).devicePixelRatio).ceil();
    final avatarFallback = Container(
      color: xc.fill,
      alignment: Alignment.center,
      child: Icon(Icons.code_rounded, size: 20, color: xc.textSecondary),
    );
    final topInset = MediaQuery.of(context).padding.top;
    final sourceReadme = (_fullReadme ?? _excerpt ?? item.readmeExcerpt).trim();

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
                        ClipOval(
                          child: SizedBox(
                            width: 52,
                            height: 52,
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
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 14,
                      runSpacing: 6,
                      children: [
                        _compactStat(
                          xc,
                          Icons.star_rounded,
                          _compactNumber(item.stars),
                        ),
                        _compactStat(
                          xc,
                          Icons.call_split_rounded,
                          _compactNumber(item.forks),
                        ),
                        if (item.starsPeriod > 0)
                          _compactStat(
                            xc,
                            Icons.arrow_upward_rounded,
                            '今日 +${_compactNumber(item.starsPeriod)}',
                            color: xc.green,
                          ),
                        if ((item.streakDays ?? 0) >= 2)
                          _compactStat(
                            xc,
                            Icons.local_fire_department_rounded,
                            '连续上榜 ${item.streakDays} 天',
                            color: xc.orange,
                          ),
                        if ((item.starGrowth7d ?? 0) > 0)
                          _compactStat(
                            xc,
                            Icons.trending_up_rounded,
                            '7 日 +${_compactNumber(item.starGrowth7d!)}',
                            color: xc.green,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (_details != null) ...[
                const SizedBox(height: 12),
                _buildDetailsCard(xc, _details!),
              ],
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
                    Row(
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
                        const Spacer(),
                        if (_canLoadFullReadme) ...[
                          GestureDetector(
                            onTap: _loadingFullReadme ? null : _loadFullReadme,
                            behavior: HitTestBehavior.opaque,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_loadingFullReadme)
                                  CupertinoActivityIndicator(
                                    radius: 6,
                                    color: xc.textSecondary,
                                  )
                                else
                                  Icon(
                                    Icons.unfold_more_rounded,
                                    size: 14,
                                    color: xc.accent,
                                  ),
                                const SizedBox(width: 3),
                                Text(
                                  _loadingFullReadme ? '加载中' : '加载全文',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: xc.accent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                        ],
                        _buildReadmeStatus(xc),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (sourceReadme.isNotEmpty)
                      MarkdownBody(
                        data: _displayReadme(sourceReadme),
                        selectable: true,
                        styleSheet: _readmeStyleSheet(xc),
                        imageBuilder: _buildMarkdownImage,
                        onTapLink: (_, href, __) {
                          if (href != null) _openUrl(href);
                        },
                      )
                    else if (_loadingFullReadme || _loadingExcerpt)
                      Row(
                        children: [
                          CupertinoActivityIndicator(
                            radius: 7,
                            color: xc.textSecondary,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            '正在获取 README…',
                            style: TextStyle(
                              fontSize: 14,
                              color: xc.textSecondary,
                            ),
                          ),
                        ],
                      )
                    else
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '暂无 README 内容，可点击右上角图标前往 GitHub 查看完整文档。',
                            style: TextStyle(
                              fontSize: 15,
                              color: xc.textSecondary,
                            ),
                          ),
                          if (widget.repoService != null) ...[
                            const SizedBox(height: 8),
                            GestureDetector(
                              onTap: _loadFullReadme,
                              behavior: HitTestBehavior.opaque,
                              child: Text(
                                '重新获取 README',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: xc.accent,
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
                    tooltip: '分享卡片',
                    icon: Icon(
                      Icons.ios_share_rounded,
                      size: 19,
                      color: xc.textPrimary,
                    ),
                    onPressed: () => SharePosterSheet.show(context, item),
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

  bool get _canLoadFullReadme {
    if (widget.repoService == null || _fullReadme != null) return false;
    final current = (_excerpt ?? _item.readmeExcerpt).trim();
    if (current.isEmpty) return false;
    return current.length >= 3000;
  }

  String _displayReadme(String source) {
    if (_showOriginalReadme || _readmeZh == null) return source;
    return _readmeZh!;
  }

  String _compactNumber(int value) {
    if (value >= 1000) {
      final k = (value / 1000).toStringAsFixed(1);
      return '${k.endsWith('.0') ? k.substring(0, k.length - 2) : k}k';
    }
    return '$value';
  }

  String _formatDate(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)}';
  }

  Widget _buildDetailsCard(XColors xc, RepoDetails d) {
    final info = <Widget>[
      if (d.license != null) _detailInfo(xc, Icons.balance_rounded, d.license!),
      if (d.pushedAt != null)
        _detailInfo(xc, Icons.update_rounded, '更新于 ${_formatDate(d.pushedAt)}'),
      if (d.openIssues != null)
        _detailInfo(xc, Icons.error_outline_rounded, '${d.openIssues} 个 Issue'),
      if (d.archived)
        _detailInfo(xc, Icons.archive_outlined, '已归档', color: xc.orange),
    ];
    if (info.isEmpty && d.topics.isEmpty && d.homepage == null) {
      return const SizedBox.shrink();
    }
    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (info.isNotEmpty) Wrap(spacing: 16, runSpacing: 8, children: info),
          if (d.topics.isNotEmpty) ...[
            if (info.isNotEmpty) const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final topic in d.topics.take(8))
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: xc.fill,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '#$topic',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: xc.textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (d.homepage != null) ...[
            if (info.isNotEmpty || d.topics.isNotEmpty)
              const SizedBox(height: 10),
            GestureDetector(
              onTap: () => _openUrl(d.homepage!),
              behavior: HitTestBehavior.opaque,
              child: Row(
                children: [
                  Icon(Icons.link_rounded, size: 14, color: xc.accent),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      d.homepage!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: xc.accent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _detailInfo(
    XColors xc,
    IconData icon,
    String text, {
    Color? color,
  }) {
    final foreground = color ?? xc.textSecondary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: foreground),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            color: foreground,
          ),
        ),
      ],
    );
  }

  Widget _buildMarkdownImage(Uri uri, String? title, String? alt) {
    final url = uri.toString();
    final xc = XColors(Theme.of(context).brightness == Brightness.dark);
    final optimized = ImageUrlHelper.optimizedUrl(url, width: 720);
    final candidates = <String>[
      if (optimized != null) optimized,
      url,
    ];
    final dpr = MediaQuery.of(context).devicePixelRatio;
    final px = ((MediaQuery.of(context).size.width - 32) * dpr)
        .ceil()
        .clamp(360, 1080);
    return GestureDetector(
      onTap: () => _showImagePreview(candidates),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SmartImage(
          urls: candidates,
          fit: BoxFit.contain,
          memCacheWidth: px,
          placeholder: Container(height: 120, color: xc.fill),
          errorWidget: const SizedBox.shrink(),
        ),
      ),
    );
  }

  void _showImagePreview(List<String> urls) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black,
      builder: (dialogContext) => Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              minScale: 0.8,
              maxScale: 4,
              child: Center(
                child: SmartImage(
                  urls: urls,
                  fit: BoxFit.contain,
                  placeholder: const CupertinoActivityIndicator(
                    color: Colors.white,
                  ),
                  errorWidget: const Icon(
                    Icons.broken_image_outlined,
                    color: Colors.white54,
                    size: 40,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: MediaQuery.of(dialogContext).padding.top + 8,
            right: 12,
            child: IconButton(
              icon: const Icon(Icons.close_rounded, color: Colors.white),
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
          ),
        ],
      ),
    );
  }

  /// One shared stylesheet for both original and translated README so the
  /// typography stays identical after translation.
  MarkdownStyleSheet _readmeStyleSheet(XColors xc) {
    return MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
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
    );
  }

  Widget _buildReadmeStatus(XColors xc) {
    if (_readmeTranslating) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CupertinoActivityIndicator(radius: 6, color: xc.textSecondary),
          const SizedBox(width: 6),
          Text(
            '正在翻译…',
            style: TextStyle(
              fontSize: 12,
              height: 16 / 12,
              color: xc.textSecondary,
            ),
          ),
        ],
      );
    }
    final hasTranslation = _readmeZh != null && _readmeZh!.isNotEmpty;
    if (!hasTranslation) return const SizedBox.shrink();
    return GestureDetector(
      onTap: () => setState(() => _showOriginalReadme = !_showOriginalReadme),
      behavior: HitTestBehavior.opaque,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.translate_rounded, size: 12, color: xc.accent),
          const SizedBox(width: 4),
          Text(
            _showOriginalReadme ? '查看译文' : '已翻译 · 查看原文',
            style: TextStyle(
              fontSize: 12,
              height: 16 / 12,
              fontWeight: FontWeight.w500,
              color: xc.accent,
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

  Widget _compactStat(
    XColors xc,
    IconData icon,
    String text, {
    Color? color,
  }) {
    final foreground = color ?? xc.textSecondary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: foreground),
        const SizedBox(width: 3),
        Text(
          text,
          style: TextStyle(
            fontSize: 12.5,
            height: 16 / 12.5,
            fontWeight: FontWeight.w500,
            color: foreground,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  Widget _buildGallery(XColors xc, List<List<String>> gallery) {
    final dpr = MediaQuery.of(context).devicePixelRatio;
    final px = ((MediaQuery.of(context).size.width - 32) * dpr)
        .ceil()
        .clamp(360, 1080);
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
              return GestureDetector(
                onTap: () => _showImagePreview(gallery[index]),
                child: SmartImage(
                  urls: gallery[index],
                  fit: BoxFit.contain,
                  memCacheWidth: px,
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
