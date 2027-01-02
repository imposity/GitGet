class RepoItem {
  final int rank;
  final String id;
  final String fullName;
  final String owner;
  final String name;
  final String url;
  final String description;
  final String language;
  final String languageColor;
  final int stars;
  final int forks;
  final int starsPeriod;
  final String period;
  final String category;
  final String authorAvatar;
  final String? coverImage;

  /// Average cover color (`#RRGGBB`) baked by the scraper; used as a
  /// zero-byte placeholder while the cover image loads.
  final String? coverColor;
  final List<String> gallery;
  final String readmeExcerpt;

  /// Pre-translated Chinese description baked by GitHub Actions.
  final String? descriptionZh;

  /// Pre-translated Chinese README excerpt baked by GitHub Actions.
  final String? readmeZh;

  /// Consecutive days this repo appeared on the daily trending list.
  final int? streakDays;

  /// Star growth over the last 7 days (null until 7 days of history exist).
  final int? starGrowth7d;

  /// Repo-relative WebP paths under `data/` (e.g. `images/covers/x.webp`),
  /// served from jsDelivr CDN with zero on-device translation/compression.
  final String? avatarLocal;

  /// Resolution (px) of the cached `avatar_local` WebP; 0 for legacy data
  /// baked at 96px or for repos that only have a remote avatar.
  final int avatarSize;

  final String? coverLocal;
  final List<String> galleryLocal;

  const RepoItem({
    required this.rank,
    required this.id,
    required this.fullName,
    required this.owner,
    required this.name,
    required this.url,
    required this.description,
    required this.language,
    required this.languageColor,
    required this.stars,
    required this.forks,
    required this.starsPeriod,
    required this.period,
    required this.category,
    required this.authorAvatar,
    required this.coverImage,
    this.coverColor,
    required this.gallery,
    required this.readmeExcerpt,
    this.descriptionZh,
    this.readmeZh,
    this.streakDays,
    this.starGrowth7d,
    this.avatarLocal,
    this.avatarSize = 0,
    this.coverLocal,
    this.galleryLocal = const [],
  });

  static String? _nonEmptyString(dynamic value) {
    final s = value?.toString().trim();
    return (s == null || s.isEmpty) ? null : s;
  }

  factory RepoItem.fromJson(Map<String, dynamic> json) {
    return RepoItem(
      rank: (json['rank'] as num?)?.toInt() ?? 0,
      id: json['id']?.toString() ?? '',
      fullName: json['full_name']?.toString() ?? '',
      owner: json['owner']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      url: json['url']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      language: json['language']?.toString() ?? 'Unknown',
      languageColor: json['language_color']?.toString() ?? '#6366F1',
      stars: (json['stars'] as num?)?.toInt() ?? 0,
      forks: (json['forks'] as num?)?.toInt() ?? 0,
      starsPeriod: (json['stars_period'] as num?)?.toInt() ?? 0,
      period: json['period']?.toString() ?? 'daily',
      category: json['category']?.toString() ?? 'Tools',
      authorAvatar: json['author_avatar']?.toString() ?? '',
      coverImage: _nonEmptyString(json['cover_image']),
      coverColor: _nonEmptyString(json['cover_color']),
      gallery: (json['gallery'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      readmeExcerpt: json['readme_excerpt']?.toString() ?? '',
      descriptionZh: _nonEmptyString(json['description_zh']),
      readmeZh: _nonEmptyString(json['readme_zh']),
      streakDays: (json['streak_days'] as num?)?.toInt(),
      starGrowth7d: (json['star_growth_7d'] as num?)?.toInt(),
      avatarLocal: _nonEmptyString(json['avatar_local']),
      avatarSize: (json['avatar_size'] as num?)?.toInt() ?? 0,
      coverLocal: _nonEmptyString(json['cover_local']),
      galleryLocal: (json['gallery_local'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .where((e) => e.trim().isNotEmpty)
              .toList() ??
          const [],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'rank': rank,
      'id': id,
      'full_name': fullName,
      'owner': owner,
      'name': name,
      'url': url,
      'description': description,
      'description_zh': descriptionZh,
      'readme_zh': readmeZh,
      'streak_days': streakDays,
      'star_growth_7d': starGrowth7d,
      'language': language,
      'language_color': languageColor,
      'stars': stars,
      'forks': forks,
      'stars_period': starsPeriod,
      'period': period,
      'category': category,
      'author_avatar': authorAvatar,
      'avatar_local': avatarLocal,
      'avatar_size': avatarSize,
      'cover_image': coverImage,
      'cover_color': coverColor,
      'cover_local': coverLocal,
      'gallery': gallery,
      'gallery_local': galleryLocal,
      'readme_excerpt': readmeExcerpt,
    };
  }

  String get formattedStars {
    if (stars >= 1000) {
      return '${(stars / 1000).toStringAsFixed(1)}k';
    }
    return stars.toString();
  }
}

class TrendingFeed {
  final String period;
  final String updatedAt;
  final List<RepoItem> items;
  final bool isOfflineFallback;

  const TrendingFeed({
    required this.period,
    required this.updatedAt,
    required this.items,
    this.isOfflineFallback = false,
  });
}
