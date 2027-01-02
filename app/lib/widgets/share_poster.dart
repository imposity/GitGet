import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../models/repo_item.dart';
import '../theme/x_theme.dart';
import '../utils/image_url_helper.dart';
import '../utils/native_bridge.dart';
import 'smart_image.dart';

/// Poster preview sheet: renders the repo as a shareable Xiaohongshu-style
/// card image that can be saved to the gallery or shared to other apps.
class SharePosterSheet extends StatefulWidget {
  final RepoItem item;

  const SharePosterSheet({super.key, required this.item});

  static Future<void> show(BuildContext context, RepoItem item) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SharePosterSheet(item: item),
    );
  }

  @override
  State<SharePosterSheet> createState() => _SharePosterSheetState();
}

class _SharePosterSheetState extends State<SharePosterSheet> {
  final GlobalKey _posterKey = GlobalKey();
  bool _busy = false;
  String? _hint;

  String get _fileName {
    final safe =
        widget.item.fullName.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return 'gitget_$safe.png';
  }

  Future<Uint8List?> _capture() async {
    try {
      final boundary = _posterKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  void _showHint(String message) {
    if (!mounted) return;
    setState(() => _hint = message);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
          content: Text(message),
        ),
      );
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    final bytes = await _capture();
    if (bytes == null) {
      setState(() => _busy = false);
      _showHint('生成图片失败，请重试');
      return;
    }
    final ok = await NativeBridge.saveImageToGallery(bytes, _fileName);
    if (!mounted) return;
    setState(() => _busy = false);
    _showHint(ok ? '已保存到相册' : '当前平台暂不支持保存到相册');
  }

  Future<void> _share() async {
    if (_busy) return;
    setState(() => _busy = true);
    final bytes = await _capture();
    if (bytes == null) {
      setState(() => _busy = false);
      _showHint('生成图片失败，请重试');
      return;
    }
    final text =
        '${widget.item.fullName} — ${widget.item.descriptionZh ?? widget.item.description}';
    final ok = await NativeBridge.shareImage(bytes, _fileName, text: text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) return;
    await Clipboard.setData(ClipboardData(text: '${widget.item.url}\n$text'));
    _showHint('当前平台不支持图片分享，已复制项目信息');
  }

  @override
  Widget build(BuildContext context) {
    final xc = XColors(Theme.of(context).brightness == Brightness.dark);
    final screenHeight = MediaQuery.of(context).size.height;
    return Container(
      constraints: BoxConstraints(maxHeight: screenHeight * 0.92),
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        16 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: BoxDecoration(
        color: xc.bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: xc.separator,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Text(
                '分享卡片',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: xc.textPrimary,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                behavior: HitTestBehavior.opaque,
                child: Icon(
                  Icons.close_rounded,
                  size: 22,
                  color: xc.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Flexible(
            child: SingleChildScrollView(
              child: Center(
                child: SizedBox(
                  width: 330,
                  child: RepaintBoundary(
                    key: _posterKey,
                    child: _PosterCard(item: widget.item),
                  ),
                ),
              ),
            ),
          ),
          if (_hint != null) ...[
            const SizedBox(height: 8),
            Text(
              _hint!,
              style: TextStyle(fontSize: 12.5, color: xc.textSecondary),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _save,
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: const Text('保存到相册'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: xc.textPrimary,
                      side: BorderSide(color: xc.separator),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _share,
                    icon: _busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.ios_share_rounded, size: 18),
                    label: const Text('分享给朋友'),
                    style: FilledButton.styleFrom(
                      backgroundColor: xc.accent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PosterCard extends StatelessWidget {
  final RepoItem item;

  const _PosterCard({required this.item});

  static const _ink = Color(0xFF111111);
  static const _sub = Color(0xFF6B6B70);
  static const _bg = Color(0xFFFFFFFF);
  static const _soft = Color(0xFFF2F2F7);
  static const _accent = Color(0xFF007AFF);
  static const _green = Color(0xFF34C759);

  String _compact(int value) {
    if (value >= 1000) {
      final k = (value / 1000).toStringAsFixed(1);
      return '${k.endsWith('.0') ? k.substring(0, k.length - 2) : k}k';
    }
    return '$value';
  }

  @override
  Widget build(BuildContext context) {
    final coverCandidates = ImageUrlHelper.coverCandidates(item);
    final avatarCandidates = ImageUrlHelper.avatarCandidates(item);
    final description = (item.descriptionZh?.trim().isNotEmpty ?? false)
        ? item.descriptionZh!
        : item.description;

    return Container(
      decoration: BoxDecoration(
        color: _bg,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Cover
          SizedBox(
            width: double.infinity,
            height: 168,
            child: coverCandidates.isNotEmpty
                ? SmartImage(
                    urls: coverCandidates,
                    fit: BoxFit.cover,
                    memCacheWidth: 660,
                    placeholder: Container(color: _soft),
                    errorWidget: _coverFallback(),
                  )
                : _coverFallback(),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ClipOval(
                      child: SizedBox(
                        width: 36,
                        height: 36,
                        child: SmartImage(
                          urls: avatarCandidates,
                          fit: BoxFit.cover,
                          memCacheWidth: 144,
                          memCacheHeight: 144,
                          placeholder: Container(color: _soft),
                          errorWidget: Container(
                            color: _soft,
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.code_rounded,
                              size: 16,
                              color: _sub,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.fullName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              height: 20 / 16,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                              color: _ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: _parseColor(item.languageColor),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                item.language,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: _sub,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  description,
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    height: 1.5,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _tag('#${item.category}'),
                    _tag('#${item.language}'),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _soft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      _stat(Icons.star_rounded, _compact(item.stars)),
                      const SizedBox(width: 16),
                      _stat(Icons.call_split_rounded, _compact(item.forks)),
                      if (item.starsPeriod > 0) ...[
                        const SizedBox(width: 16),
                        _stat(
                          Icons.arrow_upward_rounded,
                          '今日 +${_compact(item.starsPeriod)}',
                          color: _green,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: _ink,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.explore_rounded,
                        size: 14,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 7),
                    const Text(
                      'GitGet',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(width: 5),
                    const Text(
                      '· 每日精选',
                      style: TextStyle(fontSize: 12, color: _sub),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item.fullName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontSize: 11, color: _sub),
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

  Widget _coverFallback() {
    return Container(
      color: _soft,
      alignment: Alignment.center,
      child: const Icon(Icons.auto_awesome_rounded, size: 34, color: _sub),
    );
  }

  Widget _tag(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: _accent.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
          color: _accent,
        ),
      ),
    );
  }

  Widget _stat(IconData icon, String text, {Color color = _ink}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color == _ink ? _sub : color),
        const SizedBox(width: 3),
        Text(
          text,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }

  Color _parseColor(String hex) {
    final cleaned = hex.replaceFirst('#', '');
    final value = int.tryParse(cleaned, radix: 16);
    if (value == null) return _accent;
    return Color(cleaned.length <= 6 ? 0xFF000000 | value : value);
  }
}
