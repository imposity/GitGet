import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/repo_item.dart';
import '../services/bookmark_service.dart';
import '../widgets/repo_card.dart';

class DetailPage extends StatefulWidget {
  final RepoItem item;
  final BookmarkService bookmarkService;

  const DetailPage({
    super.key,
    required this.item,
    required this.bookmarkService,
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
      const SnackBar(content: Text('已复制 git clone 命令')),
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
    final item = widget.item;
    final gallery = item.gallery;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1F2328),
        elevation: 0,
        title: Row(
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: const Color(0xFFF0F2F5),
              backgroundImage: item.authorAvatar.isNotEmpty
                  ? CachedNetworkImageProvider(item.authorAvatar)
                  : null,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                item.owner,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 90),
        children: [
          if (gallery.isNotEmpty) _buildGallery(gallery),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.fullName,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1F2328),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  item.description,
                  style: const TextStyle(
                    fontSize: 15,
                    height: 1.5,
                    color: Color(0xFF24292F),
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _tagChip('#${item.category}', const Color(0xFFFF2442)),
                    _tagChip(
                      item.language,
                      parseHexColor(item.languageColor),
                    ),
                    _tagChip('★ ${item.stars}', const Color(0xFF1F2328)),
                    _tagChip('Fork ${item.forks}', const Color(0xFF57606A)),
                  ],
                ),
                const Divider(height: 28),
                const Text(
                  'README 精选摘要',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1F2328),
                  ),
                ),
                const SizedBox(height: 10),
                if (item.readmeExcerpt.isNotEmpty)
                  MarkdownBody(
                    data: item.readmeExcerpt,
                    selectable: true,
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
                  const Text(
                    '暂无 README 内容，可点击右下角前往 GitHub 查看完整文档。',
                    style: TextStyle(color: Color(0xFF8C959F)),
                  ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: AnimatedBuilder(
        animation: widget.bookmarkService,
        builder: (context, _) {
          final bookmarked = widget.bookmarkService.isBookmarked(item.id);
          return Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(
                top: BorderSide(color: Colors.grey.shade200),
              ),
            ),
            child: Row(
              children: [
                OutlinedButton.icon(
                  onPressed: () => widget.bookmarkService.toggleBookmark(item),
                  icon: Icon(
                    bookmarked ? Icons.favorite : Icons.favorite_border,
                    color: bookmarked
                        ? const Color(0xFFFF2442)
                        : const Color(0xFF57606A),
                  ),
                  label: Text(bookmarked ? '已收藏' : '收藏'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF1F2328),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _copyCloneCommand,
                  icon: const Icon(Icons.copy, size: 17),
                  label: const Text('Clone'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF1F2328),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _openInBrowser,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFF2442),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                    child: const Text('打开 GitHub'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildGallery(List<String> gallery) {
    return Column(
      children: [
        SizedBox(
          height: 240,
          child: PageView.builder(
            itemCount: gallery.length,
            onPageChanged: (i) => setState(() => _currentSlide = i),
            itemBuilder: (context, index) {
              return Container(
                color: const Color(0xFFF7F8FA),
                child: CachedNetworkImage(
                  imageUrl: gallery[index],
                  fit: BoxFit.contain,
                  placeholder: (_, __) => const Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  errorWidget: (_, __, ___) => const Center(
                    child: Icon(Icons.broken_image_outlined, size: 36),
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
                return Container(
                  width: active ? 14 : 6,
                  height: 6,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: active
                        ? const Color(0xFFFF2442)
                        : const Color(0xFFD0D7DE),
                    borderRadius: BorderRadius.circular(3),
                  ),
                );
              }),
            ),
          ),
      ],
    );
  }

  Widget _tagChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
