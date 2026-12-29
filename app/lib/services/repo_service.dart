import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../models/repo_item.dart';

class RepoService {
  /// Replace `<YOUR_GITHUB_USERNAME>` after pushing this repo to GitHub.
  /// Example: https://cdn.jsdelivr.net/gh/alice/gitget@main/data
  static const String remoteBaseUrl =
      'https://raw.githubusercontent.com/YOUR_GITHUB_USERNAME/gitget/main/data';

  static bool get isRemoteConfigured =>
      !remoteBaseUrl.contains('YOUR_GITHUB_USERNAME');

  Future<TrendingFeed> fetchTrending({String period = 'daily'}) async {
    if (isRemoteConfigured) {
      try {
        final uri = Uri.parse('$remoteBaseUrl/$period.json');
        final response = await http.get(uri).timeout(
              const Duration(seconds: 10),
            );
        if (response.statusCode == 200) {
          final map = json.decode(utf8.decode(response.bodyBytes))
              as Map<String, dynamic>;
          return _parseFeed(map, period: period, isOfflineFallback: false);
        }
      } catch (_) {
        // Fall through to bundled offline fallback
      }
    }

    final rawAsset = await rootBundle.loadString('assets/data/daily.json');
    final map = json.decode(rawAsset) as Map<String, dynamic>;
    return _parseFeed(map, period: period, isOfflineFallback: true);
  }

  TrendingFeed _parseFeed(
    Map<String, dynamic> map, {
    required String period,
    required bool isOfflineFallback,
  }) {
    final rawItems = (map['items'] as List<dynamic>? ?? const []);
    final items = rawItems
        .map((e) => RepoItem.fromJson(e as Map<String, dynamic>))
        .toList();
    return TrendingFeed(
      period: map['period']?.toString() ?? period,
      updatedAt: map['updated_at']?.toString() ?? '',
      items: items,
      isOfflineFallback: isOfflineFallback,
    );
  }
}
