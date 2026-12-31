/// Protects non-translatable Markdown constructs (code blocks, inline code,
/// commands, links, images, HTML tags, entities, URLs and punctuation-only
/// spans) with placeholders so a machine translator only rewrites prose, and
/// restores them verbatim afterwards.
class ReadmeTranslator {
  ReadmeTranslator._();

  static final RegExp _fenceRe = RegExp(r'^\s*(```|~~~)');
  static final RegExp _linePrefixRe = RegExp(
    r'^(\s*(?:#{1,6}\s+|>\s?|[-*+]\s+|\d+[.)]\s+)?)',
  );
  static final RegExp _htmlTagRe = RegExp(r'^</?[A-Za-z][^>]*>');
  static final RegExp _entityRe = RegExp(
    r'^&(?:[A-Za-z][A-Za-z0-9]{1,10}|#\d{1,5}|#x[0-9A-Fa-f]{1,4});',
  );
  static final RegExp _urlRe = RegExp(r'^https?://[^\s<>()\[\]"' "'" r']+');
  static final RegExp _placeholderRe = RegExp(r'⟦\s*(\d+)\s*⟧');
  static final RegExp _bracketPlaceholderRe =
      RegExp(r'\[{1,2}\s*(\d+)\s*\]{1,2}');

  static String _token(int index) => '⟦$index⟧';

  /// Returns the protected source (prose left intact, everything else swapped
  /// for `⟦n⟧` tokens) plus the token payloads for [restore].
  static ProtectedReadme protect(String markdown) {
    final tokens = <String>[];
    String hold(String value) {
      tokens.add(value);
      return _token(tokens.length - 1);
    }

    final out = StringBuffer();
    final lines = markdown.split('\n');
    String? fence;

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (i > 0) out.write('\n');

      final fenceMatch = _fenceRe.firstMatch(line);
      if (fence != null) {
        out.write(hold(line));
        if (fenceMatch != null && line.trimLeft().startsWith(fence)) {
          fence = null;
        }
        continue;
      }
      if (fenceMatch != null) {
        fence = fenceMatch.group(1)!;
        out.write(hold(line));
        continue;
      }
      if (line.trim().isEmpty) {
        out.write(line);
        continue;
      }
      out.write(_protectLine(line, hold));
    }

    return ProtectedReadme(out.toString(), tokens);
  }

  /// Restores every placeholder in [translated]. Returns null when the
  /// translator dropped or mangled a token, so callers can fall back to the
  /// original README instead of showing a broken document.
  static String? restore(String translated, List<String> tokens) {
    if (tokens.isEmpty) return translated;

    var pattern = _placeholderRe;
    if (!pattern.hasMatch(translated)) {
      // Some translators normalise the bracket glyphs; accept [[n]] / [n].
      pattern = _bracketPlaceholderRe;
      if (!pattern.hasMatch(translated)) return null;
    }

    final seen = <int>{};
    var invalid = false;
    final result = translated.replaceAllMapped(pattern, (match) {
      final index = int.tryParse(match.group(1)!);
      if (index == null || index < 0 || index >= tokens.length) {
        invalid = true;
        return match.group(0)!;
      }
      seen.add(index);
      return tokens[index];
    });
    if (invalid || seen.length != tokens.length) return null;
    return result;
  }

  static String _protectLine(String line, String Function(String) hold) {
    final out = StringBuffer();
    final prefix = _linePrefixRe.firstMatch(line)?.group(1) ?? '';
    var i = 0;
    if (prefix.isNotEmpty) {
      out.write(hold(prefix));
      i = prefix.length;
    }

    final text = StringBuffer();
    void flushText() {
      if (text.isEmpty) return;
      final value = text.toString();
      text.clear();
      out.write(_shouldSkip(value) ? hold(value) : value);
    }

    while (i < line.length) {
      final ch = line[i];

      if (ch == '`') {
        final run = _runLength(line, i, '`');
        final close = line.indexOf('`' * run, i + run);
        if (close != -1) {
          flushText();
          out.write(hold(line.substring(i, close + run)));
          i = close + run;
          continue;
        }
      }

      if (ch == '[' ||
          (ch == '!' && i + 1 < line.length && line[i + 1] == '[')) {
        final end = _parseLinkOrImage(line, i);
        if (end != null) {
          flushText();
          out.write(hold(line.substring(i, end)));
          i = end;
          continue;
        }
      }

      if (ch == '<') {
        final comment =
            line.startsWith('<!--', i) ? line.indexOf('-->', i + 4) : -1;
        if (comment != -1) {
          flushText();
          out.write(hold(line.substring(i, comment + 3)));
          i = comment + 3;
          continue;
        }
        final tag = _htmlTagRe.firstMatch(line.substring(i));
        if (tag != null) {
          flushText();
          out.write(hold(tag.group(0)!));
          i += tag.group(0)!.length;
          continue;
        }
        final autoLink =
            RegExp(r'^<https?://[^>]+>').firstMatch(line.substring(i));
        if (autoLink != null) {
          flushText();
          out.write(hold(autoLink.group(0)!));
          i += autoLink.group(0)!.length;
          continue;
        }
      }

      if (ch == '&') {
        final entity = _entityRe.firstMatch(line.substring(i));
        if (entity != null) {
          flushText();
          out.write(hold(entity.group(0)!));
          i += entity.group(0)!.length;
          continue;
        }
      }

      if (ch == 'h' || ch == 'H') {
        final url = _urlRe.firstMatch(line.substring(i));
        if (url != null) {
          flushText();
          out.write(hold(url.group(0)!));
          i += url.group(0)!.length;
          continue;
        }
      }

      // Table pipes and emphasis markers are structural markdown; keep pipes
      // as tokens so table cells are translated independently.
      if (ch == '|') {
        flushText();
        out.write(hold(ch));
        i++;
        continue;
      }

      text.write(ch);
      i++;
    }
    flushText();
    return out.toString();
  }

  static int _runLength(String s, int start, String char) {
    var end = start;
    while (end < s.length && s[end] == char) {
      end++;
    }
    return end - start;
  }

  /// Parses `[text](url)`, `![alt](src)` or reference links at [start] and
  /// returns the exclusive end index, or null when it is not a link/image.
  static int? _parseLinkOrImage(String s, int start) {
    var i = start;
    if (s[i] == '!') i++;
    if (i >= s.length || s[i] != '[') return null;

    final close = _matchDelimiter(s, i, '[', ']');
    if (close == null) return null;

    final next = close + 1;
    if (next < s.length && s[next] == '(') {
      final paren = _matchDelimiter(s, next, '(', ')');
      if (paren != null) return paren + 1;
      return null;
    }
    if (next < s.length && s[next] == '[') {
      final ref = _matchDelimiter(s, next, '[', ']');
      if (ref != null) return ref + 1;
    }
    return null;
  }

  static int? _matchDelimiter(
      String s, int openIndex, String open, String close) {
    var depth = 0;
    for (var i = openIndex; i < s.length; i++) {
      final c = s[i];
      if (c == '\\') {
        i++;
        continue;
      }
      if (c == open) {
        depth++;
      } else if (c == close) {
        depth--;
        if (depth == 0) return i;
      }
    }
    return null;
  }

  /// True when a prose span has nothing worth translating (no Latin letters or
  /// already mostly Chinese).
  static bool _shouldSkip(String value) {
    if (value.trim().isEmpty) return true;
    final latin = RegExp(r'[A-Za-z]').allMatches(value).length;
    if (latin < 2) return true;
    final cjk = RegExp(r'[\u4e00-\u9fff]').allMatches(value).length;
    final visible = value.replaceAll(RegExp(r'\s'), '').length;
    if (visible == 0) return true;
    return cjk / visible > 0.35;
  }
}

class ProtectedReadme {
  final String encoded;
  final List<String> tokens;

  const ProtectedReadme(this.encoded, this.tokens);
}
