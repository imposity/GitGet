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

  Future<String?> _tryGoogleTranslate(
    String text, {
    Duration timeout = const Duration(seconds: 8),
  }) async {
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
      final resp = await http.get(uri).timeout(timeout);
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

  /// Translates arbitrary (possibly long) Markdown-ish text in chunks.
  ///
  /// Paragraphs without real prose (only placeholders / punctuation, e.g.
  /// badge-only HTML blocks) are passed through untouched because providers
  /// like MyMemory strip placeholder brackets from token-only input. Google
  /// Translate is probed first with a short timeout; when it is unreachable
  /// (common on mainland China networks) it falls back to MyMemory, which
  /// only accepts small queries and is therefore called sequentially in
  /// byte-sized pieces. Returns null when every provider failed.
  Future<String?> translateText(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;

    final blocks = trimmed.split(RegExp(r'\n{2,}'));
    final output = <String>[];
    var anyTranslated = false;
    var i = 0;
    while (i < blocks.length) {
      final prose = _hasProse(blocks[i]);
      var j = i;
      final run = <String>[];
      while (j < blocks.length && _hasProse(blocks[j]) == prose) {
        run.add(blocks[j]);
        j++;
      }
      final joined = run.join('\n\n');
      if (!prose) {
        output.add(joined);
      } else {
        final translated = await _translateProseRun(joined);
        if (translated == null) return null;
        output.add(translated);
        anyTranslated = true;
      }
      i = j;
    }
    return anyTranslated ? output.join('\n\n') : null;
  }

  static const int _googleChunkLimit = 1500;
  static const int _myMemoryChunkLimit = 420;
  static const int _myMemoryByteLimit = 450;

  static final RegExp _placeholderTokenRe = RegExp(r'⟦\s*\d+\s*⟧');

  /// True when [block] contains at least one word worth translating once
  /// placeholders are stripped.
  static bool _hasProse(String block) {
    final stripped = block.replaceAll(_placeholderTokenRe, ' ');
    return RegExp(r'[A-Za-z]{2,}').hasMatch(stripped);
  }

  Future<String?> _translateProseRun(String text) async {
    final googleChunks = splitIntoChunks(text, _googleChunkLimit);
    if (googleChunks.isNotEmpty) {
      final first = await _tryGoogleTranslate(
        googleChunks.first,
        timeout: const Duration(milliseconds: 2500),
      );
      if (first != null && first.trim().isNotEmpty) {
        if (googleChunks.length == 1) return first.trim();
        final rest = await _translateChunks(
          googleChunks.skip(1).join('\n\n'),
          _googleChunkLimit,
          _tryGoogleTranslate,
        );
        if (rest != null) return '${first.trim()}\n\n$rest';
      }
    }

    final pieces = <String>[];
    for (final chunk in splitIntoChunks(text, _myMemoryChunkLimit)) {
      pieces.addAll(_splitByBytes(chunk, _myMemoryByteLimit));
    }
    if (pieces.isEmpty) return null;
    final results = List<String?>.filled(pieces.length, null);
    var next = 0;
    Future<void> worker() async {
      while (true) {
        final index = next++;
        if (index >= pieces.length) return;
        final piece = pieces[index];
        final translated =
            await _tryMyMemory(piece) ?? await _tryMyMemory(piece);
        if (translated == null || translated.trim().isEmpty) return;
        results[index] = translated.trim();
      }
    }

    // MyMemory tolerated 3 concurrent requests in practice and returns much
    // faster than a fully sequential loop.
    await Future.wait([worker(), worker(), worker()]);
    if (results.any((r) => r == null)) return null;
    return results.join('\n');
  }

  Future<String?> _translateChunks(
    String text,
    int maxChars,
    Future<String?> Function(String chunk) translate,
  ) async {
    final chunks = splitIntoChunks(text, maxChars);
    if (chunks.isEmpty) return null;
    final results = List<String?>.filled(chunks.length, null);

    var next = 0;
    Future<void> worker() async {
      while (true) {
        final index = next++;
        if (index >= chunks.length) return;
        final translated = await translate(chunks[index]);
        if (translated == null || translated.trim().isEmpty) return;
        results[index] = translated.trim();
      }
    }

    // Two concurrent requests keep latency low without tripping rate limits.
    await Future.wait([worker(), worker()]);
    if (results.any((r) => r == null)) return null;
    return results.join('\n\n');
  }

  /// Splits [text] into pieces whose UTF-8 encoding stays under [maxBytes],
  /// preferring whitespace / line boundaries.
  static List<String> _splitByBytes(String text, int maxBytes) {
    if (utf8.encode(text).length <= maxBytes) return [text];
    final pieces = <String>[];
    var start = 0;
    while (start < text.length) {
      var end = start;
      var bytes = 0;
      var lastBreak = -1;
      while (end < text.length) {
        final unit = text.codeUnitAt(end);
        final isSurrogate =
            unit >= 0xD800 && unit <= 0xDBFF && end + 1 < text.length;
        final charLen = isSurrogate ? 2 : 1;
        final byteLen = utf8.encode(text.substring(end, end + charLen)).length;
        if (bytes + byteLen > maxBytes) break;
        bytes += byteLen;
        end += charLen;
        final ch = text[end - 1];
        if (ch == ' ' || ch == '\n') lastBreak = end;
      }
      if (end == start) end = start + 1;
      var cut = end;
      if (end < text.length && lastBreak > start + (end - start) ~/ 2) {
        cut = lastBreak;
      }
      // Never split inside a ⟦n⟧ placeholder.
      if (cut > start) {
        final open = text.lastIndexOf('⟦', cut - 1);
        final close = text.lastIndexOf('⟧', cut - 1);
        if (open > close && open > start) cut = open;
      }
      if (cut <= start) cut = end;
      final piece = text.substring(start, cut).trim();
      if (piece.isNotEmpty) pieces.add(piece);
      start = cut;
    }
    return pieces;
  }

  /// Splits [text] on paragraph boundaries (falling back to lines) so that
  /// each chunk stays under [maxChars] without cutting words or tokens apart.
  static List<String> splitIntoChunks(String text, int maxChars) {
    final chunks = <String>[];
    final paragraphs = text.split(RegExp(r'\n{2,}'));
    final buffer = StringBuffer();

    void flush() {
      if (buffer.isNotEmpty) {
        chunks.add(buffer.toString());
        buffer.clear();
      }
    }

    void addPiece(String piece) {
      if (buffer.isNotEmpty && buffer.length + 2 + piece.length > maxChars) {
        flush();
      }
      if (buffer.isNotEmpty) buffer.write('\n\n');
      buffer.write(piece);
    }

    for (final paragraph in paragraphs) {
      if (paragraph.trim().isEmpty) continue;
      if (paragraph.length <= maxChars) {
        addPiece(paragraph);
        continue;
      }
      flush();
      final lines = paragraph.split('\n');
      final lineBuffer = StringBuffer();
      void flushLines() {
        if (lineBuffer.isNotEmpty) {
          chunks.add(lineBuffer.toString());
          lineBuffer.clear();
        }
      }

      for (final line in lines) {
        if (line.length > maxChars) {
          flushLines();
          chunks.addAll(_hardSplit(line, maxChars));
          continue;
        }
        if (lineBuffer.isNotEmpty &&
            lineBuffer.length + 1 + line.length > maxChars) {
          flushLines();
        }
        if (lineBuffer.isNotEmpty) lineBuffer.write('\n');
        lineBuffer.write(line);
      }
      flushLines();
    }
    flush();
    return chunks;
  }

  static List<String> _hardSplit(String line, int maxChars) {
    final parts = <String>[];
    var start = 0;
    while (start < line.length) {
      var end = (start + maxChars).clamp(0, line.length);
      if (end < line.length) {
        // Prefer breaking at whitespace.
        final space = line.lastIndexOf(' ', end);
        if (space > start + maxChars ~/ 2) {
          end = space + 1;
        } else {
          // Never cut through a ⟦n⟧ placeholder.
          final open = line.lastIndexOf('⟦', end);
          final close = line.lastIndexOf('⟧', end);
          if (open > close && open > start) end = open;
        }
      }
      parts.add(line.substring(start, end).trim());
      start = end;
    }
    return parts.where((p) => p.isNotEmpty).toList();
  }

  int get cachedCount => _cache.length;

  /// Removes every cached translation (used by the settings page).
  Future<void> clearCache() async {
    _cache.clear();
    _failed.clear();
    _inFlight.clear();
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_storageKey);
    } catch (_) {
      // Ignore persistence errors
    }
  }

  /// Stores an externally produced translation (e.g. a protected README) in
  /// the persistent cache so reopening the page is instant.
  Future<void> cacheTranslation(
      String id, String original, String translated) async {
    final key = keyFor(id, original);
    _cache[key] = translated.trim();
    _failed.remove(key);
    notifyListeners();
    await _persist();
  }
}
