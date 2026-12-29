import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../models/repo_item.dart';

Color parseHexColor(String hex, {Color fallback = const Color(0xFF6366F1)}) {
  final cleaned = hex.replaceAll('#', '').trim();
  if (cleaned.length == 6) {
    return Color(int.tryParse('FF$cleaned', radix: 16) ?? fallback.value);
  }
  if (cleaned.length == 8) {
    return Color(int.tryParse(cleaned, radix: 16) ?? fallback.value);
  }
  return fallback;
}

class RepoCard extends StatelessWidget {
  final RepoItem item;
  final bool isBookmarked;
  final VoidCallback onTap;
  final VoidCallback onBookmarkTap;

  const RepoCard({
    super.key,
    required this.item,
    required this.isBookmarked,
    required this.onTap,
    required this.onBookmarkTap,
  });

  @override
  Widget build(BuildContext context) {
    final langColor = parseHexColor(item.languageColor);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildCover(langColor),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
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
                      height: 1.35,
                      color: Color(0xFF57606A),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 10,
                        backgroundColor: const Color(0xFFF0F2F5),
                        backgroundImage: item.authorAvatar.isNotEmpty
                            ? CachedNetworkImageProvider(item.authorAvatar)
                            : null,
                        child: item.authorAvatar.isEmpty
                            ? const Icon(Icons.code, size: 12)
                            : null,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          item.owner,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF6E7781),
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: onBookmarkTap,
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isBookmarked
                                    ? Icons.favorite
                                    : Icons.favorite_border,
                                size: 15,
                                color: isBookmarked
                                    ? const Color(0xFFFF2442)
                                    : const Color(0xFF8C959F),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                item.formattedStars,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFF6E7781),
                                ),
                              ),
                            ],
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
      ),
    );
  }

  Widget _buildCover(Color langColor) {
    final hasImage =
        item.coverImage != null && item.coverImage!.trim().isNotEmpty;

    return Stack(
      children: [
        if (hasImage)
          AspectRatio(
            aspectRatio: 1.15,
            child: CachedNetworkImage(
              imageUrl: item.coverImage!,
              fit: BoxFit.cover,
              placeholder: (_, __) => _buildFallbackCard(langColor, compact: true),
              errorWidget: (_, __, ___) =>
                  _buildFallbackCard(langColor, compact: true),
            ),
          )
        else
          _buildFallbackCard(langColor, compact: false),
        if (item.starsPeriod > 0)
          Positioned(
            top: 8,
            right: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.65),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '+${item.starsPeriod} ★',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        Positioned(
          top: 8,
          left: 8,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.9),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              item.category,
              style: const TextStyle(
                color: Color(0xFF1F2328),
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFallbackCard(Color langColor, {required bool compact}) {
    return Container(
      width: double.infinity,
      height: compact ? null : 132,
      padding: const EdgeInsets.fromLTRB(12, 34, 12, 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            langColor.withOpacity(0.85),
            langColor.withOpacity(0.55),
            const Color(0xFF1F2328),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.2),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              item.language,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            item.fullName,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w700,
              height: 1.25,
            ),
          ),
        ],
      ),
    );
  }
}
