import 'package:flutter_test/flutter_test.dart';
import 'package:gitget/models/repo_item.dart';
import 'package:gitget/services/repo_service.dart';
import 'package:gitget/utils/image_url_helper.dart';

RepoItem _item({String? avatarLocal, int avatarSize = 0, String avatar = ''}) {
  return RepoItem(
    rank: 1,
    id: 'owner/repo',
    fullName: 'owner/repo',
    owner: 'owner',
    name: 'repo',
    url: 'https://github.com/owner/repo',
    description: 'desc',
    language: 'Dart',
    languageColor: '#00B4AB',
    stars: 10,
    forks: 2,
    starsPeriod: 3,
    period: 'daily',
    category: 'Mobile',
    authorAvatar: avatar,
    coverImage: null,
    gallery: const [],
    readmeExcerpt: '',
    avatarLocal: avatarLocal,
    avatarSize: avatarSize,
  );
}

void main() {
  test('upgradeGithubAvatarUrl asks for a sharper avatar', () {
    expect(
      ImageUrlHelper.upgradeGithubAvatarUrl(
        'https://avatars.githubusercontent.com/u/199161495?s=40&v=4',
      ),
      'https://avatars.githubusercontent.com/u/199161495?s=200&v=4',
    );
    expect(
      ImageUrlHelper.upgradeGithubAvatarUrl(
        'https://github.com/owner.png?size=96',
      ),
      'https://github.com/owner.png?size=200',
    );
    expect(
      ImageUrlHelper.upgradeGithubAvatarUrl('https://example.com/a.png'),
      'https://example.com/a.png',
    );
  });

  test('legacy 96px cache yields to the 200px remote avatar', () {
    final candidates = ImageUrlHelper.avatarCandidates(
      _item(
        avatarLocal: 'images/avatars/avatar-abc.webp',
        avatarSize: 0,
        avatar: 'https://avatars.githubusercontent.com/u/1?s=40&v=4',
      ),
    );
    expect(candidates, isNotEmpty);
    expect(candidates.first, contains('wsrv.nl'));
    expect(candidates.first, contains('s%3D160'));
    expect(
      candidates,
      contains('https://avatars.githubusercontent.com/u/1?s=160&v=4'),
    );
    expect(
      candidates,
      contains(
        'https://cdn.jsdelivr.net/gh/imposity/GitGet@data/data/images/avatars/avatar-abc.webp',
      ),
    );
  });

  test('new 200px cache stays first', () {
    final candidates = ImageUrlHelper.avatarCandidates(
      _item(
        avatarLocal: 'images/avatars/avatar-abc.webp',
        avatarSize: 200,
        avatar: 'https://avatars.githubusercontent.com/u/1?s=200&v=4',
      ),
    );
    expect(
      candidates.first,
      'https://cdn.jsdelivr.net/gh/imposity/GitGet@data/data/images/avatars/avatar-abc.webp',
    );
  });

  test('list cards only get local cover candidates', () {
    final item = _item(avatar: '');
    expect(ImageUrlHelper.coverCandidates(item, localOnly: true), isEmpty);
    const local = RepoItem(
      rank: 1,
      id: 'a/b',
      fullName: 'a/b',
      owner: 'a',
      name: 'b',
      url: 'https://github.com/a/b',
      description: 'd',
      language: 'Dart',
      languageColor: '#00B4AB',
      stars: 1,
      forks: 1,
      starsPeriod: 0,
      period: 'daily',
      category: 'Tools',
      authorAvatar: '',
      coverImage: 'https://example.com/cover.png',
      coverColor: '#112233',
      gallery: const [],
      readmeExcerpt: '',
      coverLocal: 'images/covers/cover-abc.webp',
    );
    final localOnly = ImageUrlHelper.coverCandidates(local, localOnly: true);
    expect(localOnly, hasLength(3));
    expect(localOnly.every((u) => u.contains('/data/images/covers/')), isTrue);
    final withRemote = ImageUrlHelper.coverCandidates(local);
    expect(withRemote.length, greaterThan(localOnly.length));
    expect(local.coverColor, '#112233');
  });

  test('readme key matches the scraper naming', () {
    expect(RepoService.readmeKey('owner/repo'), 'owner__repo');
    expect(RepoService.readmeKey('a/b-c_d.e'), 'a__b-c_d.e');
    expect(RepoService.readmeKey('weird name/x'), 'weird_name__x');
  });

  test('RepoItem parses avatar_size and defaults to 0', () {
    final parsed = RepoItem.fromJson({
      'id': 'owner/repo',
      'full_name': 'owner/repo',
      'avatar_local': 'images/avatars/a.webp',
      'avatar_size': 200,
    });
    expect(parsed.avatarSize, 200);
    expect(parsed.toJson()['avatar_size'], 200);
    final legacy = RepoItem.fromJson({'id': 'a/b'});
    expect(legacy.avatarSize, 0);
  });
}
