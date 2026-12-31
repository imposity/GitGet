# GitGet

> 像刷小红书一样刷每日 GitHub 开源精品项目 ✨

[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.x-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Python](https://img.shields.io/badge/Python-3.11-3776AB?logo=python&logoColor=white)](https://www.python.org)
[![GitHub Actions](https://img.shields.io/badge/Actions-daily%2009%3A00%20CST-2088FF?logo=githubactions&logoColor=white)](.github/workflows/update_trending.yml)
[![CDN](https://img.shields.io/badge/CDN-jsDelivr-F38020?logo=jsdelivr&logoColor=white)](https://www.jsdelivr.com/)
[![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20iOS-3DDC84?logo=android&logoColor=white)](#)

**GitGet** 是一个「信息流」式的 GitHub 开源项目发现 App：每天自动抓取 GitHub Trending 日榜 / 周榜 / 月榜，把英文简介预翻译成中文、把封面与头像压缩成几十 KB 的 WebP，托管在静态 JSON 仓库里通过 CDN 分发，让手机端打开即见中文、图片秒开、零 API 费用。

整个项目由三部分组成：

- **Flutter App**（`app/`）：发现流、趋势榜、GitHub 全站搜索、项目详情、收藏，Apple HIG 风格界面，跟随系统深浅色。
- **数据流水线**（`scraper/` + `.github/workflows/`）：GitHub Actions 每天北京时间 09:00 运行 Python 脚本，抓取数据、预翻译、压缩图片并自动提交回仓库。
- **静态数据仓库**（`data/`）：`daily.json` / `weekly.json` / `monthly.json`、翻译与图片缓存，以及 `data/images/**` 下的 WebP 图床。

## ✨ 功能特性

| 功能 | 说明 |
| --- | --- |
| 🍜 **发现流** | 小红书式卡片信息流，支持 为你推荐 / AI / Frontend / Mobile / Backend / Tools / Game 分类；下拉刷新换一批，上滑自动加载更多 |
| 📈 **趋势榜** | 今日 / 本周 / 本月 iOS 分段控件切换，inset grouped 榜单展示排名、Star 增长、语言、简介与缩略图 |
| 🔍 **GitHub 全站搜索** | 输入关键词即可搜索整个 GitHub（按 Star 降序返回前 20），支持 `language:dart`、`stars:>10000`、`topic:ai`、`user:xxx` 等 GitHub 原生搜索语法；接口限流或断网时自动回退到本地榜单匹配 |
| 📖 **详情页** | 头像、简介（自动翻译）、标签、紧凑统计（Stars / Forks / 今日新增）、画廊轮播、README 渲染；支持复制 `git clone` 命令、右上角跳转 GitHub、收藏 |
| 🌏 **README 自动翻译** | 进入详情页即自动翻译 README，字体与原文完全一致；代码块、命令、链接、HTML 标签、URL 等特殊内容原样保留，可一键切换「已翻译 · 查看原文」 |
| 🔖 **收藏** | 本地持久化收藏夹，随时回看感兴趣的项目 |
| ⚡ **极致加载性能** | 翻译与图片压缩全部前置到 GitHub Actions，App 端直接读取 `description_zh` 与 WebP 静态图，经 jsDelivr CDN 分发，候选地址自动降级 |
| 🎨 **Apple HIG 设计** | 分组背景 + 纯色卡片 + 玻璃功能层，iOS 语义色与 Dynamic Type 字号，大标题滚动收起动效，跟随系统深浅色 |

## 📱 界面预览

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/discover.png" width="210" alt="发现页"/><br/><sub>发现 · 中文简介直出</sub></td>
    <td align="center"><img src="docs/screenshots/search.png" width="210" alt="搜索页"/><br/><sub>GitHub 全站搜索</sub></td>
    <td align="center"><img src="docs/screenshots/ranking.png" width="210" alt="趋势页"/><br/><sub>趋势 · 今日/本周/本月</sub></td>
    <td align="center"><img src="docs/screenshots/detail.png" width="210" alt="详情页"/><br/><sub>README 自动翻译</sub></td>
  </tr>
</table>

## 🏗 架构与数据流

```mermaid
flowchart LR
  subgraph cloud["GitHub Actions · 每日 09:00 (CST)"]
    A["GitHub Trending<br/>daily / weekly / monthly"] --> B["scraper/fetch_trending.py"]
    B --> C["预翻译简介<br/>translation_cache.json"]
    B --> D["下载并压缩 WebP<br/>data/images/**"]
    C --> E["daily / weekly / monthly.json<br/>+ meta.json"]
    D --> E
    E --> F["app/assets/data/daily.json<br/>离线兜底"]
  end

  E --> G["jsDelivr / fastly.jsdelivr / raw.githubusercontent"]
  G --> H["Flutter App"]
  H --> I["RepoService<br/>10 分钟内存缓存"]
  H --> J["TranslationService<br/>SharedPreferences 缓存"]
  H --> K["BookmarkService<br/>SharedPreferences 持久化"]
```

### 1. 云端数据流水线

`scraper/fetch_trending.py` 在 GitHub Actions（海外机器）上完成所有重活：

1. **抓取 Trending**：解析 GitHub Trending 日 / 周 / 月榜，提取项目基本信息、Star、语言与周期新增 Star。
2. **提取 README 封面与画廊**：过滤徽章、SVG、追踪像素等非展示图片，最多保留 1 张封面 + 3 张画廊图，并截取 README 前 3500 字符。
3. **预翻译简介**：调用免费翻译接口将英文简介译为简体中文，写入 `description_zh`；结果按 `full_name + 内容哈希` 缓存在 `data/translation_cache.json`，重复项目不会重复翻译。
4. **WebP 压缩与内容哈希命名**：头像 96px、封面 / 画廊宽 720px，统一转成 WebP 存入 `data/images/{avatars,covers,gallery}/`。文件名带内容哈希（如 `cover-<repoHash>-<contentHash>.webp`），封面变化时自动换名，避免 CDN 缓存旧图；映射关系记录在 `data/image_cache.json`。
5. **清理与输出**：删除不再被引用的旧图与失效缓存，写出三份榜单 JSON、`meta.json` 以及 App 离线兜底资源 `app/assets/data/daily.json`。

GitHub Actions 工作流见 [`.github/workflows/update_trending.yml`](.github/workflows/update_trending.yml)：

- 定时：每天 `01:00 UTC`（北京时间 09:00）自动运行，也支持手动 `workflow_dispatch`
- 并发控制：`concurrency: update-trending`，避免重复运行
- 自动提交：`chore: update daily GitHub trending data (YYYY-MM-DD)`

### 2. 图片加载策略

`app/lib/utils/image_url_helper.dart` 为每张图片生成候选地址，`SmartImage` 依次尝试、失败自动降级：

1. 预压缩 WebP 的 jsDelivr CDN 地址（`cdn.jsdelivr.net` → `fastly.jsdelivr.net`）
2. `raw.githubusercontent.com` 原始文件
3. wsrv.nl 实时裁剪 / 转 WebP（用于 GitHub 搜索等未预缓存的图片）
4. 原始远程地址

### 3. README 翻译保护机制

`app/lib/utils/readme_translator.dart` 在翻译前扫描 Markdown，把**不应翻译的内容**替换为 `⟦n⟧` 占位符，翻译完成后再原样还原：

- 围栏代码块（```` ``` ```` / `~~~`）与行内代码 `` `...` ``
- 链接与图片 `[text](url)`、`![alt](src)`（URL 与链接文字保持原样）
- HTML 标签、注释、实体（README 中大量徽章）
- 裸 URL、表格竖线、行首 Markdown 前缀（`#`、`-`、`>`、`1.` 等）
- 本身已是中文或纯符号 / 数字的片段

若翻译服务丢失了任何占位符，则放弃本次译文并展示原文，避免出现残缺的 README。原文与译文共用同一份 `MarkdownStyleSheet`，保证字体、字号、字重完全一致。

### 4. 翻译服务与缓存

`app/lib/services/translation_service.dart`：

- 简介优先使用 Actions 预翻译的 `description_zh`（0 网络请求）；未预翻译的条目（如搜索结果）走端上兜底
- 端上翻译先探测 Google Translate（2.5s 超时），不可达时自动切换 MyMemory（按 420 字符 / 450 字节分片、3 并发、失败重试一次）
- 翻译结果写入 `SharedPreferences` 持久化缓存，再次打开同一项目无需等待

### 5. 搜索实现

`app/lib/services/repo_service.dart` 的 `searchRepositories()` 调用 GitHub Search API：

```http
GET https://api.github.com/search/repositories?q=<query>&sort=stars&order=desc&per_page=20
```

- 输入防抖 450ms，回车立即搜索；10 分钟内存缓存 + 并发请求去重
- 结果顶部显示 `total_count`：「共 N 个结果 · 显示 Star 最高的 20 个」
- 遇到 403 / 429 限流或网络异常时，回退到本地榜单池匹配（支持关键词 AND 与 `language:`、`stars:>`、`user:` / `org:`、`topic:` 限定符），并在顶部用橙色文字提示

## 📦 数据字段

`data/*.json` 中每个项目包含以下字段：

| 字段 | 说明 |
| --- | --- |
| `id` / `full_name` / `owner` / `name` | 仓库标识，如 `flutter/flutter` |
| `url` | GitHub 仓库地址 |
| `description` | 原始英文简介 |
| `description_zh` | 预翻译的中文简介（可能为 `null`，此时回退原文） |
| `language` / `language_color` | 主要语言及 GitHub 语言色 |
| `stars` / `forks` / `stars_period` | Star 数、Fork 数、本周期新增 Star |
| `period` / `category` / `rank` | 所属榜单、分类、排名 |
| `author_avatar` / `avatar_local` | 头像远程地址 / 预压缩 WebP 相对路径 |
| `cover_image` / `cover_local` | 封面远程地址 / 预压缩 WebP 相对路径 |
| `gallery` / `gallery_local` | 画廊远程地址列表 / 预压缩 WebP 路径列表 |
| `readme_excerpt` | README 前 3500 字符，用于详情页展示与自动翻译 |

`meta.json` 记录最近更新时间与各榜单条数；`translation_cache.json`、`image_cache.json` 为增量缓存，供 Actions 下次运行时复用。

## 📂 项目结构

```text
GitGet/
├── .github/workflows/
│   └── update_trending.yml          # 每日定时抓取并提交 JSON + WebP + 缓存
├── scraper/
│   ├── fetch_trending.py            # 抓取 Trending、预翻译、WebP 压缩与缓存
│   └── requirements.txt
├── data/
│   ├── daily.json / weekly.json / monthly.json
│   ├── meta.json
│   ├── translation_cache.json       # 翻译缓存（增量更新）
│   ├── image_cache.json             # 图片地址 → WebP 映射缓存
│   └── images/
│       ├── avatars/  covers/  gallery/
├── docs/screenshots/                # README 预览截图
└── app/                             # Flutter 移动端
    ├── assets/data/daily.json       # 离线兜底数据
    ├── pubspec.yaml
    ├── test/                        # 单元测试与 Widget 测试
    └── lib/
        ├── main.dart                # 入口、主题模式、底部悬浮 Tab 栏
        ├── theme/x_theme.dart       # Apple HIG 语义色与字号 token
        ├── models/repo_item.dart    # 数据模型（含 description_zh / *_local）
        ├── services/
        │   ├── repo_service.dart    # 榜单 / 发现流 / GitHub 搜索 / 缓存
        │   ├── translation_service.dart  # 端上翻译与持久化缓存
        │   └── bookmark_service.dart     # 本地收藏
        ├── pages/
        │   ├── discover_page.dart   # 发现流 + 搜索
        │   ├── ranking_page.dart    # 趋势榜
        │   ├── bookmarks_page.dart  # 收藏
        │   └── detail_page.dart     # 详情页 + README 翻译
        ├── widgets/
        │   ├── large_title_bar.dart # 自定义大标题栏（滚动收起动效）
        │   ├── glass_widgets.dart   # GlassPanel / SurfaceCard
        │   ├── repo_card.dart       # 信息流卡片
        │   ├── smart_image.dart     # 多候选图片自动降级
        │   ├── translatable_text.dart # 预翻译直出 + 原文切换
        └── utils/
            ├── image_url_helper.dart  # CDN 候选 URL 生成
            └── readme_translator.dart # README 占位符保护与还原
```

## 🚀 快速开始

### 环境要求

- Flutter SDK 3.x（Dart `>=3.2.0 <4.0.0`）
- Python 3.11+（仅本地运行爬虫时需要）
- Android SDK / Xcode（按目标平台）

### 1. 运行 Flutter App

```bash
cd app
flutter pub get
flutter run
```

构建 Android 安装包：

```bash
flutter build apk --release
# 产物：app/build/app/outputs/flutter-apk/app-release.apk
```

> 未配置远程地址或断网时，App 会自动加载打包在 `assets/data/daily.json` 中的离线数据。

### 2. 更新数据

**方式 A：GitHub Actions（推荐）**

1. 将仓库推送到 GitHub，进入 **Actions** 标签页，手动运行一次 `Update GitHub Trending Data` 验证流程；
2. 之后每天北京时间 09:00 自动更新并提交 `data/` 与 `app/assets/data/daily.json`。

**方式 B：本地运行爬虫**

```bash
pip install -r scraper/requirements.txt
python scraper/fetch_trending.py
```

脚本会直接改写 `data/` 下的 JSON、WebP 与缓存文件，并同步更新 `app/assets/data/daily.json`。

### 3. 换成自己的仓库地址

项目默认指向 `imposity/GitGet`，Fork 或改名后请同步修改：

- `app/lib/utils/image_url_helper.dart` → `cdnBases`、`rawDataBase`
- `app/lib/services/repo_service.dart` → `remoteBaseUrls`

## 🧪 测试与质量

```bash
cd app
flutter analyze
flutter test
```

- `flutter analyze`：无 error / warning（仅 Flutter 3.50 自带的 `material` / `cupertino` 弃用提示）
- `flutter test`：7 项全部通过
  - `test/repo_item_test.dart`：预翻译与本地 WebP 字段解析、CDN 候选地址
  - `test/readme_translator_test.dart`：代码 / 命令 / 链接 / HTML 保护与还原、中文跳过、占位符丢失保护、分块
  - `test/widget_test.dart`：首页渲染、大标题栏滚动收起与点击回顶

## ⚠️ 已知限制

- **GitHub 搜索限流**：未登录状态下 Search API 限制约 10 次/分钟，已通过 450ms 防抖、10 分钟缓存与本地回退缓解；触发限流时结果顶部会给出提示。
- **端上翻译额度**：Google Translate 在中国大陆网络通常不可达，会自动降级到 MyMemory（免费额度约 5000 字符/天/IP）；翻译结果已持久化缓存，长 README 首次打开可能需要数秒。
- **README 长度**：仅抓取并展示 README 前 3500 字符；GitHub 搜索结果不含 README 内容。
- **数据时效**：榜单数据随 GitHub Actions 每日更新一次，发现流下拉刷新会尝试实时请求 GitHub Search API 获取新项目。

## 🙏 致谢

- [Flutter](https://flutter.dev) · [flutter_markdown](https://pub.dev/packages/flutter_markdown) · [cached_network_image](https://pub.dev/packages/cached_network_image) · [url_launcher](https://pub.dev/packages/url_launcher) · [shared_preferences](https://pub.dev/packages/shared_preferences)
- [jsDelivr](https://www.jsdelivr.com/) · [wsrv.nl](https://wsrv.nl/) · [MyMemory](https://mymemory.translated.net/) · [GitHub Trending](https://github.com/trending)
- 界面设计参考 Apple Human Interface Guidelines

---

<p align="center"><sub>如果这个项目对你有帮助，欢迎点一个 ⭐ Star 支持一下～</sub></p>
