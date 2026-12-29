import 'package:flutter/material.dart';

import '../services/translation_service.dart';
import '../theme/x_theme.dart';

/// Shows a Chinese translation instantly when one was pre-baked by GitHub
/// Actions ([pretranslatedText]); otherwise falls back to on-device background
/// translation via [TranslationService] (e.g. for GitHub Search results).
///
/// A clickable badge toggles between the translation and the original text.
class TranslatableText extends StatefulWidget {
  final String id;
  final String originalText;

  /// Pre-translated Chinese text from the static JSON (`description_zh`).
  /// When present, no network request is ever made for this item.
  final String? pretranslatedText;

  final TranslationService? translationService;
  final TextStyle style;
  final String? suffixTags;
  final int? maxLines;

  const TranslatableText({
    super.key,
    required this.id,
    required this.originalText,
    required this.translationService,
    required this.style,
    this.pretranslatedText,
    this.suffixTags,
    this.maxLines,
  });

  @override
  State<TranslatableText> createState() => _TranslatableTextState();
}

class _TranslatableTextState extends State<TranslatableText> {
  bool _showOriginal = false;

  /// Returns the usable pre-baked translation, or null if the original is
  /// already Chinese / the pre-baked value is missing or identical.
  String? _usablePretranslation() {
    final original = widget.originalText.trim();
    final pre = widget.pretranslatedText?.trim();
    if (pre == null || pre.isEmpty) return null;
    if (original.isEmpty || pre == original) return null;
    if (TranslationService.isMostlyChinese(original)) return null;
    return pre;
  }

  void _ensureFallbackTranslation() {
    if (_usablePretranslation() != null) return;
    widget.translationService?.ensureTranslated(
      widget.id,
      widget.originalText,
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensureFallbackTranslation();
    });
  }

  @override
  void didUpdateWidget(covariant TranslatableText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id ||
        oldWidget.originalText != widget.originalText ||
        oldWidget.pretranslatedText != widget.pretranslatedText) {
      _showOriginal = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _ensureFallbackTranslation();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = widget.translationService;
    final pre = _usablePretranslation();

    if (service == null) {
      return _buildContent(pre);
    }

    return AnimatedBuilder(
      animation: service,
      builder: (context, _) {
        // Pre-baked translation always wins and needs zero network calls.
        final translated =
            pre ?? service.getTranslated(widget.id, widget.originalText);
        return _buildContent(translated);
      },
    );
  }

  Widget _buildContent(String? translated) {
    final hasTranslation = translated != null && translated.isNotEmpty;
    final display =
        (hasTranslation && !_showOriginal) ? translated : widget.originalText;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildText(display),
        if (hasTranslation) ...[
          const SizedBox(height: 6),
          GestureDetector(
            onTap: () => setState(() => _showOriginal = !_showOriginal),
            behavior: HitTestBehavior.opaque,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 2.5,
              ),
              decoration: BoxDecoration(
                color: _showOriginal
                    ? XTheme.blue.withValues(alpha: 0.12)
                    : XTheme.blue.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: XTheme.blue.withValues(alpha: 0.35),
                  width: 0.7,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.translate_rounded,
                    size: 11.5,
                    color: XTheme.blue,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _showOriginal ? '原文 · 点击看译文' : '已翻译 · 点击看原文',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: XTheme.blue,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildText(String content) {
    final suffix = widget.suffixTags;
    if (suffix == null || suffix.isEmpty) {
      return Text(
        content,
        maxLines: widget.maxLines,
        overflow: widget.maxLines != null ? TextOverflow.ellipsis : null,
        style: widget.style,
      );
    }

    return RichText(
      maxLines: widget.maxLines,
      overflow:
          widget.maxLines != null ? TextOverflow.ellipsis : TextOverflow.clip,
      text: TextSpan(
        style: widget.style,
        children: [
          TextSpan(text: '$content '),
          TextSpan(
            text: suffix,
            style: const TextStyle(
              color: XTheme.blue,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
