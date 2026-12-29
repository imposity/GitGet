import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class TranslationService extends ChangeNotifier {
  static const String _storageKey = 'gitget_translations_v1';

  final Map<String, String> _cache = {};
  final Set<String> _inFlight = {};
  final Set<String> _failed = {};
  bool _loaded = false;

  Future<void> init() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = json.decode(raw) as Map<String, dynamic>;
        decoded.forEach((k, v) {
          if (v is String && v.trim().isNotEmpty) {
            _cache[k] = v;
          }
        });
      } catch (_) {
        // Ignore corrupted cache
      }
    }
    _loaded = true;
    notifyListeners();
  }

  /// Cache key binds repo id and source text hash so updated descriptions re-translate.
  static String keyFor(String id, String text) => '$id::${text.hashCode}';

  static bool isMostlyChinese(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return true;
    final chineseMatches =
        RegExp(r'[\u4e00-\u9fff]').allMatches(trimmed).length;
    return chineseMatches >= 3 && (chineseMatches / trimmed.length) > 0.05;
  }

  String? getTranslated(String id, String original) {
    return _cache[keyFor(id, original)];
  }

  bool isTranslating(String id, String original) {
    return _inFlight.contains(keyFor(id, original));
  }

  /// Queue a background translation if the text is non-Chinese and not cached.
  void ensureTranslated(String id, String original) {
    final text = original.trim();
    if (text.isEmpty || isMostlyChinese(text)) return;
    final key = keyFor(id, text);
    if (_cache.containsKey(key) ||
        _inFlight.contains(key) ||
        _failed.contains(key)) {
      return;
    }
    _translateAsync(key, text);
  }

  Future<void> _translateAsync(String key, String text) async {
    _inFlight.add(key);
    String? result = await _tryGoogleTranslate(text);
    result ??= await _tryMyMemory(text);
    _inFlight.remove(key);

    if (result != null && result.trim().isNotEmpty && result.trim() != text) {
      _cache[key] = result.trim();
      await _persist();
      notifyListeners();
    } else {
      _failed.add(key);
    }
  }

  Future<String?> _tryGoogleTranslate(String text) async {
    try {
      final uri = Uri.https(
        'translate.googleapis.com',
        '/translate_a/single',
        {
          'client': 'gtx',
          'sl': 'auto',
          'tl': 'zh-CN',
          'dt': 't',
          'q': text,
        },
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) return null;
      final data = json.decode(utf8.decode(resp.bodyBytes));
      if (data is List && data.isNotEmpty && data[0] is List) {
        final buffer = StringBuffer();
        for (final seg in data[0]) {
          if (seg is List && seg.isNotEmpty && seg[0] is String) {
            buffer.write(seg[0] as String);
          }
        }
        return buffer.toString();
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<String?> _tryMyMemory(String text) async {
    try {
      final uri = Uri.https(
        'api.mymemory.translated.net',
        '/get',
        {
          'q': text,
          'langpair': 'en|zh-CN',
        },
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) return null;
      final data = json.decode(utf8.decode(resp.bodyBytes));
      if (data is Map<String, dynamic>) {
        final translated = data['responseData']?['translatedText'];
        if (translated is String && translated.trim().isNotEmpty) {
          return translated;
        }
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, json.encode(_cache));
    } catch (_) {
      // Ignore persistence errors
    }
  }
}
