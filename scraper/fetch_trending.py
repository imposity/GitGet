#!/usr/bin/env python3
"""
GitGet Data Scraper
Fetches GitHub Trending repositories (daily, weekly, monthly),
extracts clean README cover images & galleries (filtering out badges),
and outputs static JSON files for the GitGet Flutter app.
"""

from __future__ import annotations

import json
import os
import re
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime, timezone
from pathlib import Path
from typing import Any
from urllib.parse import urljoin

import requests
from bs4 import BeautifulSoup

BASE_DIR = Path(__file__).resolve().parent.parent
DATA_DIR = BASE_DIR / "data"
APP_ASSET_DIR = BASE_DIR / "app" / "assets" / "data"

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
)

CATEGORY_RULES: list[tuple[str, tuple[str, ...]]] = [
    (
        "AI",
        (
            "ai",
            "llm",
            "gpt",
            "agent",
            "rag",
            "diffusion",
            "transformer",
            "model",
            "machine learning",
            "deep learning",
            "neural",
            "openai",
            "claude",
            "gemini",
            "ollama",
            "langchain",
            "mcp",
            "vision",
            "whisper",
        ),
    ),
    (
        "Mobile",
        (
            "flutter",
            "dart",
            "react native",
            "ios",
            "android",
            "swift",
            "kotlin",
            "mobile",
            "apk",
            "expo",
        ),
    ),
    (
        "Frontend",
        (
            "react",
            "vue",
            "nextjs",
            "next.js",
            "tailwind",
            "css",
            "ui",
            "frontend",
            "svelte",
            "typescript",
            "web",
            "canvas",
            "webgl",
        ),
    ),
    (
        "Backend",
        (
            "rust",
            "go",
            "golang",
            "database",
            "sql",
            "redis",
            "docker",
            "kubernetes",
            "k8s",
            "server",
            "api",
            "microservice",
            "proxy",
            "linux",
        ),
    ),
    (
        "Game",
        (
            "game",
            "unity",
            "godot",
            "unreal",
            "pygame",
            "engine",
            "3d",
            "shader",
            "minecraft",
        ),
    ),
]


def parse_number(text: str) -> int:
    digits = re.sub(r"[^\d]", "", text or "")
    return int(digits) if digits else 0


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
    # Filter out obvious tiny SVG badges unless hosted as an image asset
    if lower.endswith(".svg") and ("badge" in lower or "logo" in lower or "icon" in lower):
        return False
    return lower.startswith("http://") or lower.startswith("https://")


def resolve_image_url(raw_url: str, full_name: str, branch: str) -> str:
    url = raw_url.strip().strip("<>\"'")
    if not url:
        return ""
    # Strip markdown title suffix if present
    url = url.split()[0]
    if url.startswith("http://") or url.startswith("https://"):
        # Convert github.com/owner/repo/blob/branch/path to raw
        blob_match = re.match(
            r"^https?://github\.com/([^/]+/[^/]+)/blob/([^/]+)/(.*)$", url
        )
        if blob_match:
            return (
                f"https://raw.githubusercontent.com/{blob_match.group(1)}/"
                f"{blob_match.group(2)}/{blob_match.group(3)}"
            )
        return url
    if url.startswith("//"):
        return f"https:{url}"
    base = f"https://raw.githubusercontent.com/{full_name}/{branch}/"
    return urljoin(base, url.lstrip("/"))


def fetch_readme_details(full_name: str) -> dict[str, Any]:
    """Fetch README.md and extract gallery images and a clean markdown excerpt."""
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

    # Extract Markdown images ![alt](url) and HTML <img src="url">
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

    # Trim README excerpt for lightweight mobile rendering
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
        author_avatar = (
            avatar_el["src"]
            if avatar_el and avatar_el.get("src")
            else f"https://github.com/{owner}.png?size=120"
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
                "language": language,
                "language_color": language_color,
                "stars": stars,
                "forks": forks,
                "stars_period": stars_period,
                "period": since,
                "category": category,
                "author_avatar": author_avatar,
                "cover_image": None,
                "gallery": [],
                "readme_excerpt": "",
            }
        )
    return items


def enrich_with_readmes(
    all_items_by_period: dict[str, list[dict[str, Any]]]
) -> dict[str, dict[str, Any]]:
    unique_names = {
        item["full_name"]
        for items in all_items_by_period.values()
        for item in items
    }
    cache: dict[str, dict[str, Any]] = {}
    with ThreadPoolExecutor(max_workers=8) as pool:
        futures = {pool.submit(fetch_readme_details, name): name for name in unique_names}
        for fut in as_completed(futures):
            name = futures[fut]
            try:
                cache[name] = fut.result()
            except Exception:
                cache[name] = {"cover_image": None, "gallery": [], "readme_excerpt": ""}

    for items in all_items_by_period.values():
        for item in items:
            details = cache.get(item["full_name"], {})
            item["cover_image"] = details.get("cover_image")
            item["gallery"] = details.get("gallery", [])
            item["readme_excerpt"] = details.get("readme_excerpt", "")
    return cache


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

    print("Enriching repositories with README images and excerpts...")
    enrich_with_readmes(all_data)

    now_iso = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    for period, items in all_data.items():
        payload = {
            "period": period,
            "updated_at": now_iso,
            "count": len(items),
            "items": items,
        }
        out_path = DATA_DIR / f"{period}.json"
        out_path.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
        print(f"Saved {out_path}")

    # Copy daily.json to Flutter assets as offline fallback
    fallback_path = APP_ASSET_DIR / "daily.json"
    fallback_path.write_text(
        (DATA_DIR / "daily.json").read_text(encoding="utf-8"), encoding="utf-8"
    )

    meta = {
        "updated_at": now_iso,
        "counts": {p: len(all_data[p]) for p in periods},
    }
    (DATA_DIR / "meta.json").write_text(
        json.dumps(meta, ensure_ascii=False, indent=2), encoding="utf-8"
    )
    print("Done!")


if __name__ == "__main__":
    main()
