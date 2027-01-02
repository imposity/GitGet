#!/usr/bin/env python3
"""
GitGet Data Scraper (Pre-translated + WebP CDN Cache Edition)

Runs in GitHub Actions (overseas, fast network):
1. Fetches GitHub Trending (daily / weekly / monthly).
2. Extracts clean README cover images & galleries (filtering out badges/SVGs).
3. Pre-translates descriptions to Simplified Chinese (description_zh) and
   caches results in data/translation_cache.json.
4. Downloads avatars / covers / gallery images, compresses them into tiny
   static WebP files under data/images/, and records the mapping in
   data/image_cache.json. Filenames include a content hash so the CDN never
   serves a stale image when a repo's cover changes.
5. Writes daily/weekly/monthly JSON + meta.json + offline fallback asset.
"""

from __future__ import annotations

import hashlib
import io
import json
import re
import time
from collections import Counter
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any
from urllib.parse import parse_qs, urlencode, urljoin, urlparse, urlunparse

from readme_translator import has_prose, protect, restore, split_prose_run

import requests
from bs4 import BeautifulSoup

try:
    from PIL import Image, ImageOps
except ImportError:
    Image = None  # type: ignore[assignment]
    ImageOps = None  # type: ignore[assignment]

BASE_DIR = Path(__file__).resolve().parent.parent
DATA_DIR = BASE_DIR / "data"
IMAGES_DIR = DATA_DIR / "images"
COVERS_DIR = IMAGES_DIR / "covers"
AVATARS_DIR = IMAGES_DIR / "avatars"
GALLERY_DIR = IMAGES_DIR / "gallery"
READMES_DIR = DATA_DIR / "readmes"
TRANSLATION_CACHE_PATH = DATA_DIR / "translation_cache.json"
TRANSLATION_META_PATH = DATA_DIR / "translation_meta.json"
TRANSLATION_TTL_DAYS = 30
TRANSLATION_MAX_ENTRIES = 2500
TRANSLATION_MAX_BYTES = 8 * 1024 * 1024
IMAGE_CACHE_PATH = DATA_DIR / "image_cache.json"
HISTORY_PATH = DATA_DIR / "history.json"
HISTORY_KEEP_DAYS = 21
README_CHUNK_CHARS = 1500
APP_ASSET_DIR = BASE_DIR / "app" / "assets" / "data"

# Max extra gallery images cached beyond the cover (cover is gallery[0]).
MAX_GALLERY_CACHE = 3
# Image compression parameters (keep files tiny: tens of KB each).
AVATAR_SIZE = 160
AVATAR_QUALITY = 76
COVER_MAX_WIDTH = 720
COVER_QUALITY = 68
GALLERY_MAX_WIDTH = 720
GALLERY_QUALITY = 66
MAX_IMAGE_BYTES = 6 * 1024 * 1024

HEADERS = {
    "User-Agent": (
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
        "AppleWebKit/537.36 (KHTML, like Gecko) "
        "Chrome/124.0.0.0 Safari/537.36"
    ),
    "Accept-Language": "en-US,en;q=0.9",
}

BADGE_DOMAINS_OR_KEYWORDS = (
    "shields.io",
    "badgen.net",
    "badge.fury.io",
    "travis-ci.",
    "circleci.com",
    "codecov.io",
    "coveralls.io",
    "github.com/workflows",
    "/actions/workflows/",
    "visitor-badge",
    "komarev.com",
    "star-history.com",
    "api.star-history.com",
    "buymeacoffee.com",
    "ko-fi.com",
    "patreon.com",
    "opencollective.com",
    "pepy.tech",
    "repology.org",
    "img.shields.io",
    "sonarcloud.io",
    "codacy.com",
    "snyk.io",
    "david-dm.org",
    "flat.badgen.net",
    "forthebadge.com",
    "gitpod.io/button",
    "vercel.com/button",
    "heroku.com/deploy",
    "discord.com/api/guilds",
    "trendshift.io/api/badge",
)

CATEGORY_RULES: list[tuple[str, tuple[str, ...]]] = [
    (
        "MCP",
        (
            "mcp", "model context protocol", "model-context-protocol",
            "mcp server", "mcp-server",
        ),
    ),
    (
        "Skill",
        (
            "claude skill", "agent skill", "claude-skill", "agent-skill",
            "anthropics/skills", "skills", "skill",
        ),
    ),
    (
        "AI",
        (
            "ai", "llm", "gpt", "agent", "rag", "diffusion", "transformer",
            "model", "machine learning", "deep learning", "neural", "openai",
            "claude", "gemini", "ollama", "langchain", "vision", "whisper",
        ),
    ),
    (
        "Mobile",
        (
            "flutter", "dart", "react native", "ios", "android", "swift",
            "kotlin", "mobile", "apk", "expo",
        ),
    ),
    (
        "Frontend",
        (
            "react", "vue", "nextjs", "next.js", "tailwind", "css", "ui",
            "frontend", "svelte", "typescript", "web", "canvas", "webgl",
        ),
    ),
    (
        "Backend",
        (
            "rust", "go", "golang", "database", "sql", "redis", "docker",
            "kubernetes", "k8s", "server", "api", "microservice", "proxy", "linux",
        ),
    ),
    (
        "Game",
        (
            "game", "unity", "godot", "unreal", "pygame", "engine", "3d",
            "shader", "minecraft",
        ),
    ),
]


def upgrade_avatar_url(url: str, size: int = AVATAR_SIZE) -> str:
    """Ask GitHub's avatar CDN for a sharper bitmap than the default 40px."""
    if not url:
        return url
    try:
        parsed = urlparse(url.strip())
        host = parsed.netloc.lower()
        if host == "avatars.githubusercontent.com":
            query = parse_qs(parsed.query)
            query["s"] = [str(size)]
            return urlunparse(parsed._replace(query=urlencode(query, doseq=True)))
        if host == "github.com" and parsed.path.lower().endswith(".png"):
            query = parse_qs(parsed.query)
            query["size"] = [str(size)]
            return urlunparse(parsed._replace(query=urlencode(query, doseq=True)))
    except Exception:
        pass
    return url


def parse_number(text: str) -> int:
    digits = re.sub(r"[^\d]", "", text or "")
    return int(digits) if digits else 0


def short_hash(value: str) -> str:
    return hashlib.sha1(value.encode("utf-8")).hexdigest()[:12]


def readme_key(full_name: str) -> str:
    """Stable per-repo filename for the on-demand README JSON (matches Dart)."""
    return re.sub(r"[^A-Za-z0-9._-]", "_", full_name.strip().replace("/", "__"))


def average_color_hex(path: Path) -> str | None:
    """Average RGB of an image, used as a zero-byte loading placeholder."""
    if Image is None:
        return None
    try:
        with Image.open(path) as img:
            r, g, b = img.convert("RGB").resize((1, 1), Image.Resampling.LANCZOS).getpixel((0, 0))
            return f"#{r:02X}{g:02X}{b:02X}"
    except Exception:
        return None


def is_mostly_chinese(text: str) -> bool:
    t = (text or "").strip()
    if not t:
        return True
    cn_count = len(re.findall(r"[\u4e00-\u9fff]", t))
    return cn_count >= 3 and (cn_count / len(t)) > 0.05


def classify_repo(language: str, description: str, full_name: str) -> str:
    haystack = f"{language} {description} {full_name}".lower()
    for category, keywords in CATEGORY_RULES:
        if any(kw in haystack for kw in keywords):
            return category
    return "Tools"


def is_valid_showcase_image(url: str) -> bool:
    if not url:
        return False
    lower = url.lower().strip()
    if lower.startswith("data:"):
        return False
    if any(bad in lower for bad in BADGE_DOMAINS_OR_KEYWORDS):
        return False
    path_only = lower.split("?")[0]
    if path_only.endswith(".svg"):
        return False
    return lower.startswith("http://") or lower.startswith("https://")


def resolve_image_url(raw_url: str, full_name: str, branch: str) -> str:
    url = raw_url.strip().strip("<>\"'")
    if not url:
        return ""
    url = url.split()[0]
    if url.startswith("http://") or url.startswith("https://"):
        gh_match = re.match(
            r"^https?://github\.com/([^/]+/[^/]+)/(?:blob|raw)/([^/]+)/(.*)$", url
        )
        if gh_match:
            return (
                f"https://raw.githubusercontent.com/{gh_match.group(1)}/"
                f"{gh_match.group(2)}/{gh_match.group(3)}"
            )
        return url
    if url.startswith("//"):
        return f"https:{url}"
    base = f"https://raw.githubusercontent.com/{full_name}/{branch}/"
    return urljoin(base, url.lstrip("/"))


# --------------------------------------------------------------------------- #
# Persistent caches
# --------------------------------------------------------------------------- #

def _load_json_dict(path: Path) -> dict[str, Any]:
    if not path.exists():
        return {}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}


def _save_json_dict(path: Path, data: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")


# --------------------------------------------------------------------------- #
# Translation
# --------------------------------------------------------------------------- #

def translation_cache_key(full_name: str, description: str) -> str:
    return f"{full_name}::{short_hash(description)}"


def translate_to_zh(text: str) -> str | None:
    cleaned = (text or "").strip()
    if not cleaned or is_mostly_chinese(cleaned):
        return None

    # 1. Google Translate free endpoint (very fast from GitHub Actions runners)
    try:
        resp = requests.get(
            "https://translate.googleapis.com/translate_a/single",
            params={
                "client": "gtx",
                "sl": "auto",
                "tl": "zh-CN",
                "dt": "t",
                "q": cleaned,
            },
            headers=HEADERS,
            timeout=8,
        )
        if resp.status_code == 200:
            data = resp.json()
            if isinstance(data, list) and data and isinstance(data[0], list):
                parts = [
                    seg[0]
                    for seg in data[0]
                    if isinstance(seg, list) and seg and isinstance(seg[0], str)
                ]
                result = "".join(parts).strip()
                if result and result != cleaned:
                    return result
    except Exception:
        pass

    # 2. MyMemory fallback (its free endpoint accepts at most 500 bytes)
    if len(cleaned.encode("utf-8")) > 450:
        return None
    try:
        resp = requests.get(
            "https://api.mymemory.translated.net/get",
            params={"q": cleaned, "langpair": "en|zh-CN"},
            headers=HEADERS,
            timeout=8,
        )
        if resp.status_code == 200:
            data = resp.json()
            translated = (data.get("responseData") or {}).get("translatedText")
            if (
                isinstance(translated, str)
                and translated.strip()
                and translated.strip() != cleaned
            ):
                return translated.strip()
    except Exception:
        pass

    return None


def translate_with_retry(text: str, attempts: int = 2) -> str | None:
    for attempt in range(attempts):
        result = translate_to_zh(text)
        if result:
            return result
        if attempt < attempts - 1:
            time.sleep(1.5 * (attempt + 1))
    return None


def prune_translation_cache(
    cache: dict[str, str],
    meta: dict[str, str],
    all_data: dict[str, list[dict[str, Any]]],
) -> int:
    """Keeps the translation cache bounded: current feeds + 30-day TTL + caps."""
    today = datetime.now(timezone.utc).strftime("%Y-%m-%d")
    for key in cache:
        meta.setdefault(key, today)

    keep: set[str] = set()
    for items in all_data.values():
        for item in items:
            name = item["full_name"]
            desc = (item.get("description") or "").strip()
            if desc:
                keep.add(translation_cache_key(name, desc))
            readme = (item.get("readme_excerpt") or "").strip()
            if readme:
                keep.add(f"readme::{name}::{short_hash(readme)}")
    for key in keep:
        if key in cache:
            meta[key] = today

    cutoff = (
        datetime.now(timezone.utc) - timedelta(days=TRANSLATION_TTL_DAYS)
    ).strftime("%Y-%m-%d")
    removed = 0
    for key in list(cache.keys()):
        if key in keep:
            continue
        last = meta.get(key, "")
        if not last or last < cutoff:
            cache.pop(key, None)
            meta.pop(key, None)
            removed += 1

    def drop_oldest(limit_check) -> None:
        nonlocal removed
        candidates = sorted(
            (k for k in cache if k not in keep), key=lambda k: meta.get(k, "")
        )
        for key in candidates:
            if not limit_check():
                break
            cache.pop(key, None)
            meta.pop(key, None)
            removed += 1

    drop_oldest(lambda: len(cache) > TRANSLATION_MAX_ENTRIES)
    drop_oldest(
        lambda: bool(cache)
        and len(json.dumps(cache, ensure_ascii=False).encode("utf-8"))
        > TRANSLATION_MAX_BYTES
    )
    for key in list(meta.keys()):
        if key not in cache:
            meta.pop(key, None)
    return removed


def pretranslate_all(
    unique_repos: dict[str, dict[str, Any]],
    translation_cache: dict[str, str],
) -> dict[str, str | None]:
    """Phase A: translate every unique description (bounded concurrency)."""
    results: dict[str, str | None] = {}
    pending: list[tuple[str, str, str]] = []

    for full_name, sample in unique_repos.items():
        desc = (sample.get("description") or "").strip()
        if not desc or is_mostly_chinese(desc):
            results[full_name] = None
            continue
        key = translation_cache_key(full_name, desc)
        cached = translation_cache.get(key)
        if cached:
            results[full_name] = cached
            continue
        pending.append((full_name, desc, key))

    print(
        f"  Translations: {len(unique_repos)} repos, "
        f"{len(results)} cached/native, {len(pending)} to translate"
    )

    if pending:
        with ThreadPoolExecutor(max_workers=3) as pool:
            futures = {
                pool.submit(translate_with_retry, desc): (full_name, key)
                for full_name, desc, key in pending
            }
            for fut in as_completed(futures):
                full_name, key = futures[fut]
                try:
                    zh = fut.result()
                except Exception:
                    zh = None
                results[full_name] = zh
                if zh:
                    translation_cache[key] = zh

    ok = sum(1 for v in results.values() if v)
    print(f"  Translations ready: {ok}/{len(results)} (failed ones fall back to original)")
    return results


def translate_markdown_to_zh(markdown: str) -> str | None:
    """Translates prose inside Markdown while protecting code/links/HTML."""
    cleaned = (markdown or "").strip()
    if not cleaned or is_mostly_chinese(cleaned):
        return None

    encoded, tokens = protect(cleaned)
    blocks = re.split(r"\n{2,}", encoded)
    output: list[str] = []
    translated_any = False
    index = 0
    while index < len(blocks):
        prose = has_prose(blocks[index])
        run: list[str] = []
        while index < len(blocks) and has_prose(blocks[index]) == prose:
            run.append(blocks[index])
            index += 1
        joined = "\n\n".join(run)
        if not prose:
            output.append(joined)
            continue
        translated_chunks: list[str] = []
        for chunk in split_prose_run(joined, README_CHUNK_CHARS):
            zh = translate_with_retry(chunk, attempts=2)
            if not zh:
                return None
            translated_chunks.append(zh.strip())
        output.append("\n\n".join(translated_chunks))
        translated_any = True

    if not translated_any:
        return None
    restored = restore("\n\n".join(output), tokens)
    if not restored:
        return None
    restored = restored.strip()
    if not restored or restored == cleaned:
        return None
    return restored


def pretranslate_readmes(
    all_data: dict[str, list[dict[str, Any]]],
    translation_cache: dict[str, str],
) -> dict[str, str | None]:
    """Translates README excerpts into `readme_zh` with incremental caching."""
    unique: dict[str, str] = {}
    for items in all_data.values():
        for item in items:
            name = item["full_name"]
            readme = (item.get("readme_excerpt") or "").strip()
            if readme and name not in unique:
                unique[name] = readme

    results: dict[str, str | None] = {}
    pending: list[tuple[str, str, str]] = []
    for name, readme in unique.items():
        if is_mostly_chinese(readme):
            results[name] = None
            continue
        key = f"readme::{name}::{short_hash(readme)}"
        cached = translation_cache.get(key)
        if cached:
            results[name] = cached
            continue
        pending.append((name, readme, key))

    print(
        f"  README translations: {len(unique)} repos, "
        f"{len(results)} cached/native, {len(pending)} to translate"
    )
    if pending:
        with ThreadPoolExecutor(max_workers=3) as pool:
            futures = {
                pool.submit(translate_markdown_to_zh, readme): (name, key)
                for name, readme, key in pending
            }
            for fut in as_completed(futures):
                name, key = futures[fut]
                try:
                    zh = fut.result()
                except Exception:
                    zh = None
                results[name] = zh
                if zh:
                    translation_cache[key] = zh
    ok = sum(1 for v in results.values() if v)
    print(f"  README translations ready: {ok}/{len(results)}")
    return results


# --------------------------------------------------------------------------- #
# History, growth metrics and hot keywords
# --------------------------------------------------------------------------- #


def update_history_and_growth(all_data: dict[str, list[dict[str, Any]]]) -> dict[str, Any]:
    """Appends today's snapshot and computes streak / 7-day star growth."""
    raw = _load_json_dict(HISTORY_PATH)
    daily_dates: dict[str, list[str]] = (
        dict(raw.get("daily")) if isinstance(raw.get("daily"), dict) else {}
    )
    stars_dates: dict[str, dict[str, int]] = (
        dict(raw.get("stars")) if isinstance(raw.get("stars"), dict) else {}
    )

    today = datetime.now(timezone.utc).strftime("%Y-%m-%d")
    daily_dates[today] = [it["full_name"] for it in all_data.get("daily", [])]
    star_map: dict[str, int] = {}
    for items in all_data.values():
        for it in items:
            star_map[it["full_name"]] = int(it.get("stars") or 0)
    stars_dates[today] = star_map

    for mapping in (daily_dates, stars_dates):
        for stale in sorted(mapping.keys())[:-HISTORY_KEEP_DAYS]:
            mapping.pop(stale, None)

    history = {"daily": daily_dates, "stars": stars_dates}
    _save_json_dict(HISTORY_PATH, history)

    dates_sorted = sorted(stars_dates.keys())
    today_dt = datetime.strptime(today, "%Y-%m-%d")
    target7 = (today_dt - timedelta(days=7)).strftime("%Y-%m-%d")
    snapshot_7: dict[str, int] | None = None
    for date_key in reversed(dates_sorted):
        if date_key <= target7:
            snapshot_7 = stars_dates[date_key]
            break

    for period, items in all_data.items():
        for it in items:
            name = it["full_name"]
            streak = 0
            cursor = today_dt
            while True:
                day_key = cursor.strftime("%Y-%m-%d")
                names = daily_dates.get(day_key)
                if names and name in names:
                    streak += 1
                    cursor -= timedelta(days=1)
                else:
                    break
            it["streak_days"] = streak if period == "daily" else None
            old_stars = snapshot_7.get(name) if snapshot_7 else None
            if old_stars is None:
                it["star_growth_7d"] = None
            else:
                it["star_growth_7d"] = max(0, int(it.get("stars") or 0) - int(old_stars))

    print(
        f"  History: {len(daily_dates)} daily snapshots, "
        f"7d growth baseline {'available' if snapshot_7 else 'pending'}"
    )
    return history


def compute_hot_keywords(all_data: dict[str, list[dict[str, Any]]], limit: int = 8) -> list[str]:
    """Derives search suggestions from trending languages and topics."""
    language_counts: Counter[str] = Counter()
    corpus_parts: list[str] = []
    for items in all_data.values():
        for it in items:
            language = (it.get("language") or "").strip()
            if language and language.lower() != "unknown":
                language_counts[language] += 1
            corpus_parts.append(
                f"{it.get('full_name') or ''} {it.get('description') or ''}"
            )
    corpus = " ".join(corpus_parts).lower()
    keywords: list[str] = [lang for lang, _ in language_counts.most_common(5)]
    seen_lower = {k.lower() for k in keywords}
    for candidate in (
        "ai",
        "llm",
        "agent",
        "cli",
        "self-hosted",
        "automation",
        "docker",
        "react",
        "rust",
        "mcp",
    ):
        if len(keywords) >= limit:
            break
        pattern = rf"\b{re.escape(candidate)}\b"
        if re.search(pattern, corpus) and candidate not in seen_lower:
            keywords.append(candidate)
            seen_lower.add(candidate)
    return keywords[:limit]


# --------------------------------------------------------------------------- #
# Image fetching + WebP compression
# --------------------------------------------------------------------------- #

def fetch_image_bytes(url: str) -> bytes | None:
    if not url:
        return None
    path_only = url.lower().split("?")[0]
    if path_only.endswith(".gif"):
        # Animated GIFs are skipped for the static WebP cache.
        return None
    try:
        resp = requests.get(url, headers=HEADERS, timeout=12)
        if resp.status_code != 200 or not resp.content:
            return None
        if len(resp.content) > MAX_IMAGE_BYTES:
            return None
        return resp.content
    except Exception:
        return None


def encode_webp(
    raw: bytes,
    *,
    max_width: int,
    quality: int,
    square_size: int | None = None,
) -> bytes | None:
    if Image is None or ImageOps is None or not raw:
        return None
    try:
        with Image.open(io.BytesIO(raw)) as img:
            if getattr(img, "is_animated", False):
                return None
            if img.width < 8 or img.height < 8:
                return None
            has_alpha = img.mode in ("RGBA", "LA", "P")
            img = img.convert("RGBA" if has_alpha else "RGB")
            if square_size is not None:
                img = ImageOps.fit(
                    img,
                    (square_size, square_size),
                    method=Image.Resampling.LANCZOS,
                )
            elif img.width > max_width:
                new_h = max(1, int(img.height * (max_width / img.width)))
                img = img.resize((max_width, new_h), Image.Resampling.LANCZOS)
            # Flatten transparent covers onto a dark surface; keep alpha for avatars.
            if square_size is None and img.mode == "RGBA":
                bg = Image.new("RGB", img.size, (15, 23, 42))
                bg.paste(img, mask=img.split()[-1])
                img = bg
            buf = io.BytesIO()
            img.save(buf, format="WEBP", quality=quality, method=6)
            return buf.getvalue()
    except Exception:
        return None


def cache_image(
    *,
    image_cache: dict[str, Any],
    used_files: set[str],
    used_keys: set[str],
    repo: str,
    kind: str,
    src_url: str | None,
    folder: str,
    max_width: int,
    quality: int,
    square_size: int | None = None,
) -> str | None:
    """Download + compress + store an image once; return path relative to data/."""
    if not src_url or Image is None:
        return None
    src_url = src_url.strip()
    if not src_url:
        return None

    key = f"{repo}|{kind}"
    cached = image_cache.get(key)
    if isinstance(cached, dict) and cached.get("src") == src_url:
        rel = str(cached.get("file") or "")
        if rel and (DATA_DIR / rel).is_file():
            used_files.add(rel)
            used_keys.add(key)
            return rel

    raw = fetch_image_bytes(src_url)
    if not raw:
        return None
    encoded = encode_webp(
        raw,
        max_width=max_width,
        quality=quality,
        square_size=square_size,
    )
    if not encoded:
        return None

    digest = hashlib.sha1(encoded).hexdigest()[:8]
    slug = short_hash(repo)
    rel = f"images/{folder}/{kind}-{slug}-{digest}.webp"
    dest = DATA_DIR / rel
    dest.parent.mkdir(parents=True, exist_ok=True)
    if not dest.exists():
        dest.write_bytes(encoded)

    image_cache[key] = {"src": src_url, "file": rel}
    used_files.add(rel)
    used_keys.add(key)
    return rel


# --------------------------------------------------------------------------- #
# README scraping
# --------------------------------------------------------------------------- #

def fetch_readme_details(full_name: str) -> dict[str, Any]:
    readme_text = ""
    used_branch = "HEAD"
    for branch in ("HEAD", "main", "master"):
        raw_url = f"https://raw.githubusercontent.com/{full_name}/{branch}/README.md"
        try:
            resp = requests.get(raw_url, headers=HEADERS, timeout=10)
            if resp.status_code == 200 and resp.text.strip():
                readme_text = resp.text
                used_branch = branch
                break
        except requests.RequestException:
            continue

    if not readme_text:
        return {"cover_image": None, "gallery": [], "readme_excerpt": ""}

    md_images = re.findall(r"!\[[^\]]*\]\(([^)]+)\)", readme_text)
    html_images = re.findall(r'<img[^>]+src=["\']([^"\']+)["\']', readme_text, re.I)

    gallery: list[str] = []
    seen: set[str] = set()
    for raw in md_images + html_images:
        resolved = resolve_image_url(raw, full_name, used_branch)
        if resolved and resolved not in seen and is_valid_showcase_image(resolved):
            seen.add(resolved)
            gallery.append(resolved)
            if len(gallery) >= 5:
                break

    excerpt = readme_text[:3500].strip()
    return {
        "cover_image": gallery[0] if gallery else None,
        "gallery": gallery,
        "readme_excerpt": excerpt,
    }


def fetch_trending_list(since: str = "daily") -> list[dict[str, Any]]:
    url = f"https://github.com/trending?since={since}"
    resp = requests.get(url, headers=HEADERS, timeout=20)
    resp.raise_for_status()
    soup = BeautifulSoup(resp.text, "html.parser")
    articles = soup.select("article.Box-row")

    items: list[dict[str, Any]] = []
    for idx, art in enumerate(articles, start=1):
        h2_a = art.select_one("h2 a")
        if not h2_a or not h2_a.get("href"):
            continue
        full_name = h2_a["href"].strip("/")
        parts = full_name.split("/")
        owner = parts[0] if len(parts) > 0 else ""
        name = parts[1] if len(parts) > 1 else full_name

        desc_el = art.select_one("p")
        description = desc_el.get_text(" ", strip=True) if desc_el else ""

        lang_el = art.select_one('[itemprop="programmingLanguage"]')
        language = lang_el.get_text(strip=True) if lang_el else "Unknown"

        color_el = art.select_one("span.repo-language-color")
        language_color = "#6366F1"
        if color_el and color_el.get("style"):
            m = re.search(r"background-color:\s*(#[0-9a-fA-F]{3,8})", color_el["style"])
            if m:
                language_color = m.group(1)

        star_links = art.select("div.f6 a")
        stars = parse_number(star_links[0].get_text(strip=True)) if len(star_links) > 0 else 0
        forks = parse_number(star_links[1].get_text(strip=True)) if len(star_links) > 1 else 0

        period_el = art.select_one("span.d-inline-block.float-sm-right")
        stars_period = parse_number(period_el.get_text(strip=True)) if period_el else 0

        avatar_el = art.select_one("img.avatar")
        author_avatar = upgrade_avatar_url(
            avatar_el["src"]
            if avatar_el and avatar_el.get("src")
            else f"https://github.com/{owner}.png?size={AVATAR_SIZE}"
        )

        category = classify_repo(language, description, full_name)
        items.append(
            {
                "rank": idx,
                "id": full_name,
                "full_name": full_name,
                "owner": owner,
                "name": name,
                "url": f"https://github.com/{full_name}",
                "description": description or "A trending open-source project on GitHub.",
                "description_zh": None,
                "language": language,
                "language_color": language_color,
                "stars": stars,
                "forks": forks,
                "stars_period": stars_period,
                "period": since,
                "category": category,
                "author_avatar": author_avatar,
                "avatar_size": AVATAR_SIZE,
                "avatar_local": None,
                "cover_color": None,
                "cover_image": None,
                "cover_local": None,
                "gallery": [],
                "gallery_local": [],
                "readme_excerpt": "",
            }
        )
    return items


# --------------------------------------------------------------------------- #
# Enrichment pipeline
# --------------------------------------------------------------------------- #

def enrich_and_cache(all_data: dict[str, list[dict[str, Any]]]) -> None:
    COVERS_DIR.mkdir(parents=True, exist_ok=True)
    AVATARS_DIR.mkdir(parents=True, exist_ok=True)
    GALLERY_DIR.mkdir(parents=True, exist_ok=True)

    unique_repos: dict[str, dict[str, Any]] = {}
    for items in all_data.values():
        for item in items:
            unique_repos.setdefault(item["full_name"], item)

    translation_cache = {
        str(k): str(v)
        for k, v in _load_json_dict(TRANSLATION_CACHE_PATH).items()
        if v
    }
    translation_meta = {
        str(k): str(v)
        for k, v in _load_json_dict(TRANSLATION_META_PATH).items()
        if v
    }
    image_cache = _load_json_dict(IMAGE_CACHE_PATH)

    # Phase A: translations (bounded concurrency so the free endpoint won't 429).
    translations = pretranslate_all(unique_repos, translation_cache)
    _save_json_dict(TRANSLATION_CACHE_PATH, translation_cache)

    used_files: set[str] = set()
    used_keys: set[str] = set()

    def process_one(full_name: str, sample: dict[str, Any]) -> dict[str, Any]:
        readme = fetch_readme_details(full_name)

        avatar_rel = cache_image(
            image_cache=image_cache,
            used_files=used_files,
            used_keys=used_keys,
            repo=full_name,
            kind="avatar",
            src_url=sample.get("author_avatar"),
            folder="avatars",
            max_width=AVATAR_SIZE,
            quality=AVATAR_QUALITY,
            square_size=AVATAR_SIZE,
        )

        cover_url = readme.get("cover_image")
        cover_rel = cache_image(
            image_cache=image_cache,
            used_files=used_files,
            used_keys=used_keys,
            repo=full_name,
            kind="cover",
            src_url=cover_url,
            folder="covers",
            max_width=COVER_MAX_WIDTH,
            quality=COVER_QUALITY,
        )

        gallery_local: list[str] = []
        if cover_rel:
            gallery_local.append(cover_rel)
        gallery = readme.get("gallery") or []
        if cover_rel and len(gallery) > 1:
            for idx, gurl in enumerate(gallery[1 : 1 + MAX_GALLERY_CACHE], start=1):
                rel = cache_image(
                    image_cache=image_cache,
                    used_files=used_files,
                    used_keys=used_keys,
                    repo=full_name,
                    kind=f"gallery{idx}",
                    src_url=gurl,
                    folder="gallery",
                    max_width=GALLERY_MAX_WIDTH,
                    quality=GALLERY_QUALITY,
                )
                if rel:
                    gallery_local.append(rel)

        cover_color = average_color_hex(DATA_DIR / cover_rel) if cover_rel else None
        return {
            **readme,
            "description_zh": translations.get(full_name),
            "avatar_local": avatar_rel,
            "cover_local": cover_rel,
            "cover_color": cover_color,
            "gallery_local": gallery_local,
        }

    # Phase B: README + images in parallel.
    enriched: dict[str, dict[str, Any]] = {}
    with ThreadPoolExecutor(max_workers=8) as pool:
        futures = {
            pool.submit(process_one, name, sample): name
            for name, sample in unique_repos.items()
        }
        for fut in as_completed(futures):
            name = futures[fut]
            try:
                enriched[name] = fut.result()
            except Exception as exc:
                print(f"  [WARN] enrich failed for {name}: {exc}")
                enriched[name] = {
                    "cover_image": None,
                    "cover_local": None,
                    "cover_color": None,
                    "avatar_local": None,
                    "gallery": [],
                    "gallery_local": [],
                    "description_zh": translations.get(name),
                    "readme_excerpt": "",
                    "readme_zh": None,
                }

    for items in all_data.values():
        for item in items:
            d = enriched.get(item["full_name"], {})
            item["cover_image"] = d.get("cover_image")
            item["cover_local"] = d.get("cover_local")
            item["cover_color"] = d.get("cover_color")
            item["avatar_local"] = d.get("avatar_local")
            item["description_zh"] = d.get("description_zh")
            item["gallery"] = d.get("gallery", [])
            item["gallery_local"] = d.get("gallery_local", [])
            item["readme_excerpt"] = d.get("readme_excerpt", "")

    # Phase C: pre-translate README excerpts so the app shows Chinese instantly.
    readme_translations = pretranslate_readmes(all_data, translation_cache)
    _save_json_dict(TRANSLATION_CACHE_PATH, translation_cache)
    for items in all_data.values():
        for item in items:
            item["readme_zh"] = readme_translations.get(item["full_name"])

    removed_translations = prune_translation_cache(
        translation_cache, translation_meta, all_data
    )
    _save_json_dict(TRANSLATION_CACHE_PATH, translation_cache)
    _save_json_dict(TRANSLATION_META_PATH, translation_meta)
    print(
        f"  Translation cache: {len(translation_cache)} entries kept, "
        f"{removed_translations} pruned"
    )

    _save_json_dict(IMAGE_CACHE_PATH, image_cache)

    # Prune stale images and cache entries no longer referenced.
    for folder in (COVERS_DIR, AVATARS_DIR, GALLERY_DIR):
        for f in folder.glob("*.webp"):
            rel = f.relative_to(DATA_DIR).as_posix()
            if rel not in used_files:
                try:
                    f.unlink()
                except OSError:
                    pass
    stale_keys = [k for k in image_cache if k not in used_keys]
    for k in stale_keys:
        image_cache.pop(k, None)
    if stale_keys:
        _save_json_dict(IMAGE_CACHE_PATH, image_cache)

    covers = sum(1 for items in all_data.values() for it in items if it.get("cover_local"))
    avatars = sum(1 for items in all_data.values() for it in items if it.get("avatar_local"))
    total_items = sum(len(items) for items in all_data.values())
    print(
        f"  Images cached: covers {covers}/{total_items}, avatars {avatars}/{total_items}"
    )


def split_readmes(all_data: dict[str, list[dict[str, Any]]]) -> None:
    """Move README excerpts out of the list JSON into per-repo files.

    README text is ~80% of the feed payload; the app fetches a single file only
    when a detail page is opened. Returns nothing; strips the fields in place.
    """
    READMES_DIR.mkdir(parents=True, exist_ok=True)
    written: set[str] = set()
    for items in all_data.values():
        for item in items:
            full_name = item["full_name"]
            key = readme_key(full_name)
            if key in written:
                continue
            written.add(key)
            payload = {
                "full_name": full_name,
                "readme_excerpt": item.get("readme_excerpt") or "",
                "readme_zh": item.get("readme_zh"),
            }
            (READMES_DIR / f"{key}.json").write_text(
                json.dumps(payload, ensure_ascii=False, separators=(",", ":")),
                encoding="utf-8",
            )
    for f in READMES_DIR.glob("*.json"):
        if f.stem not in written:
            try:
                f.unlink()
            except OSError:
                pass
    for items in all_data.values():
        for item in items:
            item.pop("readme_excerpt", None)
            item.pop("readme_zh", None)
    print(f"  README files: {len(written)} in {READMES_DIR.relative_to(DATA_DIR)}/")


def main() -> None:
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    APP_ASSET_DIR.mkdir(parents=True, exist_ok=True)

    periods = ("daily", "weekly", "monthly")
    all_data: dict[str, list[dict[str, Any]]] = {}

    for period in periods:
        print(f"Fetching GitHub Trending ({period})...")
        all_data[period] = fetch_trending_list(period)
        print(f"  -> Found {len(all_data[period])} repositories")
        time.sleep(0.5)

    print("Enriching with README images, WebP compression, and Chinese translations...")
    if Image is None:
        print("  [WARN] Pillow not installed; skipping WebP compression.")
    enrich_and_cache(all_data)
    split_readmes(all_data)
    history = update_history_and_growth(all_data)

    now_iso = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    for period, items in all_data.items():
        payload = {
            "period": period,
            "updated_at": now_iso,
            "count": len(items),
            "items": items,
        }
        out_path = DATA_DIR / f"{period}.json"
        out_path.write_text(
            json.dumps(payload, ensure_ascii=False, separators=(",", ":")),
            encoding="utf-8",
        )
        print(f"Saved {out_path}")

    fallback_path = APP_ASSET_DIR / "daily.json"
    fallback_path.write_text(
        (DATA_DIR / "daily.json").read_text(encoding="utf-8"), encoding="utf-8"
    )

    meta = {
        "updated_at": now_iso,
        "counts": {p: len(all_data[p]) for p in periods},
        "hot_keywords": compute_hot_keywords(all_data),
        "history_days": len(history.get("daily", {})),
    }
    (DATA_DIR / "meta.json").write_text(
        json.dumps(meta, ensure_ascii=False, indent=2), encoding="utf-8"
    )
    print("Done!")


if __name__ == "__main__":
    main()
