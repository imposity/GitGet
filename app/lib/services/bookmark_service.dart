import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/repo_item.dart';

class BookmarkService extends ChangeNotifier {
  static const String _storageKey = 'gitget_bookmarks_v1';
  final Map<String, RepoItem> _bookmarks = {};
  bool _loaded = false;

  /// Called after a bookmark toggle with the new state, used to mirror the
  /// change to the user's GitHub stars when connected.
  void Function(RepoItem item, bool bookmarked)? onBookmarkChanged;

  List<RepoItem> get items => _bookmarks.values.toList();
  bool get isLoaded => _loaded;

  bool isBookmarked(String repoId) => _bookmarks.containsKey(repoId);

  Future<void> init() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    final rawList = prefs.getStringList(_storageKey) ?? const [];
    for (final raw in rawList) {
      try {
        final map = json.decode(raw) as Map<String, dynamic>;
        final item = RepoItem.fromJson(map);
        _bookmarks[item.id] = item;
      } catch (_) {
        // Ignore malformed entry
      }
    }
    _loaded = true;
    notifyListeners();
  }

  Future<bool> toggleBookmark(RepoItem item) async {
    await init();
    final bool nowBookmarked;
    if (_bookmarks.containsKey(item.id)) {
      _bookmarks.remove(item.id);
      nowBookmarked = false;
    } else {
      _bookmarks[item.id] = item;
      nowBookmarked = true;
    }
    await _persist();
    notifyListeners();
    onBookmarkChanged?.call(item, nowBookmarked);
    return nowBookmarked;
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded =
        _bookmarks.values.map((e) => json.encode(e.toJson())).toList();
    await prefs.setStringList(_storageKey, encoded);
  }
}
