#!/usr/bin/env python3
"""Markdown protection helpers for pre-translating README excerpts.

Mirrors `app/lib/utils/readme_translator.dart`: code blocks, inline code,
commands, links/images, HTML tags, entities, URLs, table pipes, line prefixes
and already-Chinese spans are swapped for `⟦n⟧` placeholders before sending
prose to a translation provider, then restored verbatim.
"""

from __future__ import annotations

import re

FENCE_RE = re.compile(r"^\s*(```|~~~)")
LINE_PREFIX_RE = re.compile(
    r"^(\s*(?:#{1,6}\s+|>\s?|[-*+]\s+|\d+[.)]\s+)?)"
)
HTML_TAG_RE = re.compile(r"^</?[A-Za-z][^>]*>")
AUTOLINK_RE = re.compile(r"^<https?://[^>]+>")
ENTITY_RE = re.compile(
    r"^&(?:[A-Za-z][A-Za-z0-9]{1,10}|#\d{1,5}|#x[0-9A-Fa-f]{1,4});"
)
URL_RE = re.compile(r"^https?://[^\s<>()\[\]\"']+")
PLACEHOLDER_RE = re.compile(r"⟦\s*(\d+)\s*⟧")
BRACKET_PLACEHOLDER_RE = re.compile(r"\[{1,2}\s*(\d+)\s*\]{1,2}")
PLACEHOLDER_TOKEN_RE = re.compile(r"⟦\s*\d+\s*⟧")
LATIN_RE = re.compile(r"[A-Za-z]")
CJK_RE = re.compile(r"[\u4e00-\u9fff]")


def _token(index: int) -> str:
    return f"⟦{index}⟧"


def _should_skip(value: str) -> bool:
    if not value.strip():
        return True
    if len(LATIN_RE.findall(value)) < 2:
        return True
    cjk = len(CJK_RE.findall(value))
    visible = len(re.sub(r"\s", "", value))
    if visible == 0:
        return True
    return (cjk / visible) > 0.35


def _match_delimiter(text: str, open_index: int, open_ch: str, close_ch: str) -> int | None:
    depth = 0
    i = open_index
    while i < len(text):
        c = text[i]
        if c == "\\":
            i += 2
            continue
        if c == open_ch:
            depth += 1
        elif c == close_ch:
            depth -= 1
            if depth == 0:
                return i
        i += 1
    return None


def _parse_link_or_image(text: str, start: int) -> int | None:
    i = start
    if i < len(text) and text[i] == "!":
        i += 1
    if i >= len(text) or text[i] != "[":
        return None
    close = _match_delimiter(text, i, "[", "]")
    if close is None:
        return None
    nxt = close + 1
    if nxt < len(text) and text[nxt] == "(":
        paren = _match_delimiter(text, nxt, "(", ")")
        return None if paren is None else paren + 1
    if nxt < len(text) and text[nxt] == "[":
        ref = _match_delimiter(text, nxt, "[", "]")
        if ref is not None:
            return ref + 1
    return None


def _protect_line(line: str, hold) -> str:
    out: list[str] = []
    match = LINE_PREFIX_RE.match(line)
    prefix = match.group(1) if match else ""
    i = 0
    if prefix:
        out.append(hold(prefix))
        i = len(prefix)

    text_buf: list[str] = []

    def flush_text() -> None:
        if not text_buf:
            return
        value = "".join(text_buf)
        text_buf.clear()
        out.append(hold(value) if _should_skip(value) else value)

    while i < len(line):
        ch = line[i]

        if ch == "`":
            end = i
            while end < len(line) and line[end] == "`":
                end += 1
            run = line[i:end]
            close = line.find(run, end)
            if close != -1:
                flush_text()
                out.append(hold(line[i : close + len(run)]))
                i = close + len(run)
                continue

        if ch == "[" or (ch == "!" and i + 1 < len(line) and line[i + 1] == "["):
            link_end = _parse_link_or_image(line, i)
            if link_end is not None:
                flush_text()
                out.append(hold(line[i:link_end]))
                i = link_end
                continue

        if ch == "<":
            if line.startswith("<!--", i):
                comment_end = line.find("-->", i + 4)
                if comment_end != -1:
                    flush_text()
                    out.append(hold(line[i : comment_end + 3]))
                    i = comment_end + 3
                    continue
            tag = HTML_TAG_RE.match(line[i:])
            if tag:
                flush_text()
                out.append(hold(tag.group(0)))
                i += len(tag.group(0))
                continue
            auto = AUTOLINK_RE.match(line[i:])
            if auto:
                flush_text()
                out.append(hold(auto.group(0)))
                i += len(auto.group(0))
                continue

        if ch == "&":
            entity = ENTITY_RE.match(line[i:])
            if entity:
                flush_text()
                out.append(hold(entity.group(0)))
                i += len(entity.group(0))
                continue

        if ch in ("h", "H"):
            url = URL_RE.match(line[i:])
            if url:
                flush_text()
                out.append(hold(url.group(0)))
                i += len(url.group(0))
                continue

        if ch == "|":
            flush_text()
            out.append(hold(ch))
            i += 1
            continue

        text_buf.append(ch)
        i += 1

    flush_text()
    return "".join(out)


def protect(markdown: str) -> tuple[str, list[str]]:
    """Returns (encoded_markdown, tokens)."""
    tokens: list[str] = []

    def hold(value: str) -> str:
        tokens.append(value)
        return _token(len(tokens) - 1)

    out: list[str] = []
    fence: str | None = None
    for line in markdown.split("\n"):
        fence_match = FENCE_RE.match(line)
        if fence is not None:
            out.append(hold(line))
            if fence_match and line.lstrip().startswith(fence):
                fence = None
            continue
        if fence_match:
            fence = fence_match.group(1)
            out.append(hold(line))
            continue
        if not line.strip():
            out.append(line)
            continue
        out.append(_protect_line(line, hold))
    return "\n".join(out), tokens


def restore(translated: str, tokens: list[str]) -> str | None:
    """Restores placeholders. Returns None when any token was dropped."""
    if not tokens:
        return translated

    pattern = PLACEHOLDER_RE
    if not pattern.search(translated):
        pattern = BRACKET_PLACEHOLDER_RE
        if not pattern.search(translated):
            return None

    seen: set[int] = set()
    invalid = False

    def replace(match: re.Match[str]) -> str:
        nonlocal invalid
        index = int(match.group(1))
        if index < 0 or index >= len(tokens):
            invalid = True
            return match.group(0)
        seen.add(index)
        return tokens[index]

    result = pattern.sub(replace, translated)
    if invalid or len(seen) != len(tokens):
        return None
    return result


def has_prose(block: str) -> bool:
    stripped = PLACEHOLDER_TOKEN_RE.sub(" ", block)
    return re.search(r"[A-Za-z]{2,}", stripped) is not None


def split_prose_run(text: str, max_chars: int = 1500) -> list[str]:
    """Splits a run of prose blocks into translation chunks."""
    chunks: list[str] = []
    buf = ""
    for block in re.split(r"\n{2,}", text):
        if not block.strip():
            continue
        if len(block) <= max_chars:
            if buf and len(buf) + 2 + len(block) > max_chars:
                chunks.append(buf)
                buf = block
            else:
                buf = f"{buf}\n\n{block}" if buf else block
            continue
        if buf:
            chunks.append(buf)
            buf = ""
        lines = block.split("\n")
        line_buf = ""
        for line in lines:
            if len(line) > max_chars:
                if line_buf:
                    chunks.append(line_buf)
                    line_buf = ""
                chunks.extend(_hard_split(line, max_chars))
                continue
            if line_buf and len(line_buf) + 1 + len(line) > max_chars:
                chunks.append(line_buf)
                line_buf = line
            else:
                line_buf = f"{line_buf}\n{line}" if line_buf else line
        if line_buf:
            chunks.append(line_buf)
    if buf:
        chunks.append(buf)
    return chunks


def _hard_split(line: str, max_chars: int) -> list[str]:
    parts: list[str] = []
    start = 0
    while start < len(line):
        end = min(start + max_chars, len(line))
        if end < len(line):
            space = line.rfind(" ", start, end)
            if space > start + max_chars // 2:
                end = space + 1
            else:
                open_idx = line.rfind("⟦", start, end)
                close_idx = line.rfind("⟧", start, end)
                if open_idx > close_idx and open_idx > start:
                    end = open_idx
        piece = line[start:end].strip()
        if piece:
            parts.append(piece)
        start = end
    return parts


def _selftest() -> None:
    markdown = (
        "# Hello World\n\n"
        "Install with `npm install -g foo` and run it.\n\n"
        "```bash\ngit clone https://github.com/acme/demo.git\ncd demo\n```\n\n"
        "Visit [our site](https://example.com/docs) or <b>bold</b> &amp; more.\n\n"
        "| Feature | Description |\n| --- | --- |\n| Speed | Fast |\n"
    )
    encoded, tokens = protect(markdown)
    assert "Hello World" in encoded and "Install with" in encoded
    assert "npm install" not in encoded
    assert "git clone" not in encoded
    assert "https://example.com/docs" not in encoded
    assert "[our site]" not in encoded
    assert "<b>" not in encoded and "&amp;" not in encoded and "|" not in encoded
    assert restore(encoded, tokens) == markdown

    zh = "# 中文标题\n\nEnglish intro paragraph.\n\n纯中文段落不应该被再次翻译。\n"
    enc2, tok2 = protect(zh)
    assert "English intro paragraph." in enc2 and "纯中文段落" not in enc2
    assert restore(enc2, tok2) == zh

    enc3, tok3 = protect("Use `flutter run` to start.")
    assert restore("使用它来启动。", tok3) is None
    print("readme_translator selftest passed")


if __name__ == "__main__":
    _selftest()
