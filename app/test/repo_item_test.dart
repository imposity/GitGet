import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gitget/models/repo_item.dart';
import 'package:gitget/utils/image_url_helper.dart';

void main() {
  test('parses pre-translated description and local WebP image fields', () {
    final raw = File('assets/data/daily.json').readAsStringSync();
    final map = json.decode(raw) as Map<String, dynamic>;
    final items = (map['items'] as List<dynamic>)
        .map((e) => RepoItem.fromJson(e as Map<String, dynamic>))
        .toList();
    expect(items, isNotEmpty);

    final withZh = items.firstWhere(
      (e) => e.descriptionZh != null && e.coverLocal != null,
    );
    expect(withZh.descriptionZh, isNotEmpty);
    expect(withZh.avatarLocal, isNotNull);

    final cover = ImageUrlHelper.coverCandidates(withZh);
    expect(
      cover.first,
      startsWith(
        'https://cdn.jsdelivr.net/gh/imposity/GitGet@data/data/images/covers/',
      ),
    );
    expect(cover.last, isNot(contains('cdn.jsdelivr.net')));

    final avatar = ImageUrlHelper.avatarCandidates(withZh);
    // Legacy 96px cache entries are demoted behind the 200px remote avatar;
    // once the scraper bakes 200px WebP the CDN copy stays first.
    if (withZh.avatarSize >= 160) {
      expect(avatar.first, contains('/data/images/avatars/'));
    } else {
      expect(avatar.first, contains('wsrv.nl'));
    }
    expect(avatar.any((u) => u.contains('/data/images/avatars/')), isTrue);

    final slides = ImageUrlHelper.gallerySlides(withZh);
    expect(slides, isNotEmpty);
    expect(slides.first.first, contains('/data/images/'));
  });
}
