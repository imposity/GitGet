# GitGet

> 像刷小红书一样刷每日 GitHub 开源精品项目 ✨

[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.x-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Python](https://img.shields.io/badge/Python-3.11-3776AB?logo=python&logoColor=white)](https://www.python.org)
[![GitHub Actions](https://img.shields.io/badge/Actions-daily%2009%3A00%20CST-2088FF?logo=githubactions&logoColor=white)](.github/workflows/update_trending.yml)
[![CDN](https://img.shields.io/badge/CDN-jsDelivr-F38020?logo=jsdelivr&logoColor=white)](https://www.jsdelivr.com/)
[![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20iOS%20%7C%20Web-3DDC84?logo=android&logoColor=white)](#)

**GitGet** 是一个「信息流」式的 GitHub 开源项目发现 App：每天自动抓取 GitHub Trending 日榜 / 周榜 / 月榜，把英文简介与 README 预翻译成中文、把封面与头像压缩成几十 KB 的 WebP，托管在静态 JSON 仓库里通过 CDN 分发，让手机端打开即见中文、图片秒开、零 API 费用。

整个项目由三部分组成：

- **Flutter App**（`app/`）：发现流、趋势榜、Star 总榜、GitHub 全站搜索、项目详情、收藏、GitHub 登录与 Star 同步、个性化「我的」设置，Apple HIG 风格界面，支持跟随系统 / 手动深浅色，Android 端内置原生能力（保存 / 分享海报、每日提醒通知）。
- **数据流水线**（`scraper/` + `.github/workflows/`）：GitHub Actions 每天北京时间 09:00 运行 Python 脚本，抓取数据、预翻译简介与 README、计算连续上榜与 7 日增长、压缩图片并自动提交回仓库。
- **静态数据资产**（独立 `data` 分支的 `data/` 目录）：`daily.json` / `weekly.json` / `monthly.json`、`history.json`、`readmes/`、翻译与图片缓存，以及 `data/images/**` 下的 WebP 图床；该分支每次运行以单个滚动提交强制推送，历史不累积，避免图片把主仓库撑大。

## ✨ 功能特性

| 功能 | 说明 |
| --- | --- |
| 🍜 **发现流** | 小红书式卡片信息流，支持 为你推荐 / AI / MCP / Skill / Frontend / Mobile / Backend / Tools / Game 分类；下拉刷新换一批，上滑自动加载更多；骨架屏占位、长按可「不感兴趣」 |
| 📈 **趋势榜** | 今日 / 本周 / 本月分段控件切换，inset grouped 榜单展示排名、Star 增长、语言、简介与缩略图 |
| 🏆 **Star 总榜** | 独立「排行」页签，按 GitHub Star 数从高到低展示前 100 个项目，支持下拉刷新与离线缓存 |
| 🔗 **GitHub 同步** | Device Flow 扫码式登录 GitHub，收藏 / 取消收藏自动同步为 GitHub Star，断网时进入队列自动重试 |
| 🔍 **GitHub 全站搜索** | 输入关键词搜索整个 GitHub（按 Star 降序，每页 20 条，可继续加载更多），支持 `language:dart`、`stars:>10000`、`topic:ai`、`user:xxx` 等原生语法；内置搜索历史、热门搜索词与语言 / Star / 更新时间可视化筛选条；接口限流或断网时自动回退到本地榜单匹配 |
| 📖 **详情页** | 头像、简介（自动翻译）、标签、紧凑统计（Stars / Forks / 今日新增 / 连续上榜 / 7 日增长）、仓库元信息（License、最近更新、Issues、Topics、Homepage、归档状态）、画廊轮播与点击放大、README 渲染与全文加载；支持复制 `git clone` 命令、右上角跳转 GitHub、收藏 |
| 🖼️ **一键分享海报** | 详情页右上角生成小红书风格卡片图（封面、头像、中文简介、标签、数据与 GitGet 标识），可保存到相册或调用系统分享；原生不可用时自动降级为复制项目信息 |
| 🌏 **README 自动翻译** | 简介与 README 优先使用 Actions 预翻译结果（0 等待），未命中时端上兜底翻译；字体与原文完全一致，代码块、命令、链接、HTML 标签、URL 等特殊内容原样保留，可一键切换原文 / 译文 |
| 📊 **榜单历史与成长** | 每日记录上榜项目与 Star 快照（`history.json`），自动计算「连续上榜 N 天」与「7 日 Star 增长」 |
| 🎯 **个性化** | 首次进入引导选择感兴趣方向（AI / MCP / Skill / Frontend / Mobile / Backend / Tools / Game），之后优先展示对应分类；长按卡片可隐藏不感兴趣的项目；记录已读；可在「我的」中随时修改兴趣与管理已隐藏项目 |
| 🔖 **收藏增强** | 本地持久化收藏夹，支持关键词搜索、按语言筛选、一键导出 Markdown 到剪贴板 |
| ⚙️ **「我的」与设置** | 深浅色（跟随系统 / 浅色 / 深色）、默认显示原文、每日 09:00 热榜提醒（Android 本地通知）、清除翻译缓存 / 搜索历史 / 本地榜单缓存、查看数据更新时间与项目主页 |
| ⚡ **极致加载性能** | 翻译与图片压缩全部前置到 GitHub Actions，App 端直接读取 `description_zh` / `readme_zh` 与 WebP 静态图，经 jsDelivr CDN 分发，候选地址自动降级；榜单带磁盘缓存，断网也能浏览上次数据 |
| 🎨 **Apple HIG 设计** | 分组背景 + 纯色卡片 + 玻璃功能层，iOS 语义色与 Dynamic Type 字号，大标题滚动收起动效，浅色 / 深色双主题 |
| 🌐 **多端** | Android / iOS 原生构建，另提供 GitHub Pages 自动部署的 Flutter Web 版本 |

## 📱 界面预览

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/discover.png" width="210" alt="发现页"/><br/><sub>发现 · 兴趣优先 + 中文简介直出</sub></td>
    <td align="center"><img src="docs/screenshots/search.png" width="210" alt="搜索页"/><br/><sub>全站搜索 · 筛选条与分页</sub></td>
    <td align="center"><img src="docs/screenshots/detail.png" width="210" alt="详情页"/><br/><sub>详情 · 元信息 + README 翻译</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/poster.png" width="210" alt="分享海报"/><br/><sub>分享卡片 · 保存 / 系统分享</sub></td>
    <td align="center"><img src="docs/screenshots/profile.png" width="210" alt="我的"/><br/><sub>我的 · 外观 / 提醒 / 缓存</sub></td>
    <td align="center"><img src="docs/screenshots/bookmarks.png" width="210" alt="收藏页"/><br/><sub>收藏 · 搜索 / 语言筛选 / 导出</sub></td>
  </tr>
</table>

## 🏗 架构与数据流

```mermaid
flowchart LR
  subgraph cloud["GitHub Actions · 每日 09:00 (CST)"]
    A["GitHub Trending<br/>daily / weekly / monthly"] --> B["scraper/fetch_trending.py"]
    B --> C["预翻译简介 + README<br/>translation_cache.json"]
    B --> D["下载并压缩 WebP<br/>data/images/**"]
    B --> H["history.json<br/>连续上榜 / 7 日增长"]
    C --> E["daily / weekly / monthly.json<br/>+ meta.json (hot_keywords)"]
    D --> E
    H --> E
    E --> F["app/assets/data/daily.json<br/>离线兜底"]
  end

  E --> G["jsDelivr / fastly.jsdelivr / raw.githubusercontent"]
  G --> X["Flutter App<br/>Android / iOS / Web"]
  X --> I["RepoService<br/>内存 + 磁盘缓存"]
  X --> J["TranslationService<br/>SharedPreferences 缓存"]
  X --> K["BookmarkService<br/>SharedPreferences 持久化"]
  X --> S["SettingsService<br/>主题 / 兴趣 / 隐藏 / 历史"]
  X --> N["MethodChannel gitget/native<br/>相册 / 分享 / 每日提醒"]
```

### 1. 云端数据流水线

`scraper/fetch_trending.py` 在 GitHub Actions（海外机器）上完成所有重活：

1. **抓取 Trending**：解析 GitHub Trending 日 / 周 / 月榜，提取项目基本信息、Star、语言与周期新增 Star。
2. **提取 README 封面与画廊**：过滤徽章、SVG、追踪像素等非展示图片，最多保留 1 张封面 + 3 张画廊图，并截取 README 前 3500 字符作为 `readme_excerpt`。
3. **预翻译简介与 README**：调用免费翻译接口将英文简介译为简体中文写入 `description_zh`；再用 `scraper/readme_translator.py` 保护代码块、链接、HTML、命令等不翻译片段后，把 README 摘要译为中文写入 `readme_zh`。两类结果均按内容哈希缓存在 `data/translation_cache.json`（README key 为 `readme::<full_name>::<hash>`），内容不变就不会重复翻译；`prune_translation_cache()` 只保留当前榜单引用 + 最近 30 天使用过的条目，并限制最多 2500 条 / 8MB（`translation_meta.json` 记录最近使用日期）。
4. **历史与成长数据**：`update_history_and_growth()` 维护 `data/history.json`（`daily` 按日期记录上榜仓库、`stars` 按日期记录 Star 快照，保留最近 21 天），据此计算 `streak_days`（连续上榜天数，仅日榜）与 `star_growth_7d`（相对 7 天前快照的 Star 增长）。
5. **WebP 压缩与内容哈希命名**：头像 160px（q76）、封面 / 画廊宽 720px（q68 / q66），统一转成 WebP（method=6）存入 `data/images/{avatars,covers,gallery}/`；封面同时计算平均主色写入 `cover_color` 用作加载占位。文件名带内容哈希（如 `cover-<repoHash>-<contentHash>.webp`），封面变化时自动换名，避免 CDN 缓存旧图；映射关系记录在 `data/image_cache.json`。
6. **热门搜索词与输出**：`compute_hot_keywords()` 结合 Top 语言与语料命中词（ai / llm / agent / cli / self-hosted / automation / docker / react / rust / mcp）生成 `meta.json` 的 `hot_keywords`；`split_readmes()` 把 README 摘要与译文拆到 `data/readmes/<key>.json` 后，清理失效图片与缓存，写出三份榜单 JSON、`meta.json`、`history.json` 以及 App 离线兜底资源 `app/assets/data/daily.json`；`data/` 整体发布到 `data` 分支，主分支只提交 `app/assets/data/daily.json`。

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

`scraper/readme_translator.py` 与 `app/lib/utils/readme_translator.dart` 是一对镜像实现：翻译前扫描 Markdown，把**不应翻译的内容**替换为 `⟦n⟧` 占位符，翻译完成后再原样还原：

- 围栏代码块（```` ``` ```` / `~~~`）与行内代码 `` `...` ``
- 链接与图片 `[text](url)`、`![alt](src)`（URL 与链接文字保持原样）
- HTML 标签、注释、实体（README 中大量徽章）
- 裸 URL、表格竖线、行首 Markdown 前缀（`#`、`-`、`>`、`1.` 等）
- 本身已是中文或纯符号 / 数字的片段

若翻译服务丢失了任何占位符，则放弃本次译文并展示原文，避免出现残缺的 README。原文与译文共用同一份 `MarkdownStyleSheet`，保证字体、字号、字重完全一致。

### 4. 翻译服务与缓存

`app/lib/services/translation_service.dart`：

- 简介与 README 优先使用 Actions 预翻译的 `description_zh` / `readme_zh`（0 网络请求）；未预翻译的条目（如搜索结果、README 全文）走端上兜底
- 端上翻译先探测 Google Translate（2.5s 超时），不可达时自动切换 MyMemory（≤450 字节分片、3 并发、失败重试一次）
- 翻译结果写入 `SharedPreferences` 持久化缓存，可在「我的 → 清除翻译缓存」中查看条数并一键清空

### 5. 搜索实现

`app/lib/services/repo_service.dart` 的 `searchRepositories(query, {limit = 20, page = 1})` 调用 GitHub Search API：

```http
GET https://api.github.com/search/repositories?q=<query>&sort=stars&order=desc&per_page=20&page=<page>
```

- 输入防抖 450ms，回车立即搜索；10 分钟内存缓存 + 并发请求去重
- 结果顶部显示 `total_count`：「共 N 个结果 · 按 Star 降序」；底部「加载更多」按页追加并去重，直到 `page * perPage >= total_count`
- 可视化筛选条会把语言、Star 门槛（1k / 10k / 50k）与更新时间（最近一周 / 一月）拼进查询（`language:`、`stars:>=`、`pushed:>=`）
- 搜索框聚焦时展示最近搜索（可单条删除 / 清空）与 `meta.json` 的热门搜索词；历史最多保留 12 条
- 遇到 403 / 429 限流或网络异常时，回退到本地榜单池匹配（支持关键词 AND 与 `language:`、`stars:>`、`user:` / `org:`、`topic:` 限定符），并在顶部用橙色文字提示

### 6. 个性化与设置

`app/lib/services/settings_service.dart`（`ChangeNotifier` + `SettingsScope`）统一持久化用户偏好：

- 首次进入弹出兴趣引导（可跳过），之后发现流把命中兴趣分类的项目置前
- 长按卡片可「不感兴趣」隐藏项目；「我的 → 已隐藏的项目」可恢复或清空
- 主题模式（跟随系统 / 浅色 / 深色）通过 `MaterialApp.themeMode` 实时切换
- 「默认显示原文」控制简介与 README 是否优先展示英文
- 「每日热榜提醒」通过原生 `AlarmManager` 每天 09:00 发送本地通知（Android 13+ 首次开启会请求通知权限，重启后自动恢复）
- 数据与缓存：清除翻译缓存、搜索历史、本地榜单缓存

### 7. 原生能力（Android）

App 不依赖额外第三方插件，通过 `MethodChannel('gitget/native')`（`app/lib/utils/native_bridge.dart` ↔ `MainActivity.kt`）调用系统能力：

| 方法 | 实现 |
| --- | --- |
| `saveImageToGallery` | 通过 `MediaStore` 写入 `Pictures/GitGet/`（Android 10+ 使用 `IS_PENDING`，旧版本回退到传统存储权限） |
| `shareImage` | 写入 `cacheDir/shared/`，经 `FileProvider` 生成 `content://` URI 并调起系统分享面板（附带项目文案） |
| `setDailyReminder` | `AlarmManager.setInexactRepeating` 每天定时触发 `ReminderReceiver` 发通知；关闭时取消闹钟；`BootReceiver` 负责开机后恢复 |

Web 与桌面端自动降级：保存 / 分享不可用时复制项目信息到剪贴板，每日提醒开关会提示当前平台不支持。

## 📦 数据字段

`data/*.json` 中每个项目包含以下字段：

| 字段 | 说明 |
| --- | --- |
| `id` / `full_name` / `owner` / `name` | 仓库标识，如 `flutter/flutter` |
| `url` | GitHub 仓库地址 |
| `description` | 原始英文简介 |
| `description_zh` | 预翻译的中文简介（可能为 `null`，此时回退原文） |
| `readme_zh` | 预翻译的 README 摘要（可能为 `null`，此时端上兜底翻译） |
| `streak_days` | 连续上榜天数（仅日榜有值） |
| `star_growth_7d` | 相对 7 天前的 Star 增长（历史不足 7 天时为 `null`） |
| `language` / `language_color` | 主要语言及 GitHub 语言色 |
| `stars` / `forks` / `stars_period` | Star 数、Fork 数、本周期新增 Star |
| `period` / `category` / `rank` | 所属榜单、分类、排名 |
| `author_avatar` / `avatar_local` | 头像远程地址（已改写为 200px 高清源）/ 预压缩 WebP 相对路径 |
| `avatar_size` | 本地头像 WebP 的分辨率（160 表示高清缓存；旧数据缺省为 0，客户端会优先走远程 160px 头像） |
| `cover_image` / `cover_local` | 封面远程地址 / 预压缩 WebP 相对路径 |
| `cover_color` | 封面主色（`#RRGGBB`），App 用作零流量加载占位 |
| `gallery` / `gallery_local` | 画廊远程地址列表 / 预压缩 WebP 路径列表 |
| `readme_excerpt` / `readme_zh` | 已从列表 JSON 拆分到 `data/readmes/<key>.json`，详情页按需拉取并本地缓存（旧数据仍可能内联） |

其它数据文件：

- `meta.json`：最近更新时间、各榜单条数、`hot_keywords`、`history_days`
- `history.json`：`daily`（日期 → 上榜仓库列表）与 `stars`（日期 → 仓库 Star 快照），保留 21 天
- `translation_cache.json`、`image_cache.json`：增量缓存，供 Actions 下次运行时复用

## 📂 项目结构

```text
GitGet/
├── .github/workflows/
│   ├── update_trending.yml          # 每日定时抓取并提交 JSON + WebP + 缓存
│   └── deploy_web.yml               # Flutter Web 构建并部署 GitHub Pages
├── scraper/
│   ├── fetch_trending.py            # 抓取 Trending、预翻译、成长统计、WebP 压缩与缓存
│   ├── readme_translator.py         # README 占位符保护 / 还原（Python 端）
│   └── requirements.txt
├── data/
│   ├── daily.json / weekly.json / monthly.json
│   ├── history.json                 # 上榜历史与 Star 快照
│   ├── meta.json
│   ├── translation_cache.json       # 翻译缓存（增量更新）
│   ├── image_cache.json             # 图片地址 → WebP 映射缓存
│   └── images/
│       ├── avatars/  covers/  gallery/
├── docs/screenshots/                # README 预览截图
└── app/                             # Flutter 移动端 / Web
    ├── assets/data/daily.json       # 离线兜底数据
    ├── pubspec.yaml
    ├── test/                        # 单元测试与 Widget 测试
    ├── android/app/src/main/
    │   ├── AndroidManifest.xml      # 通知 / 存储权限、FileProvider、广播接收器
    │   └── kotlin/com/example/gitget/
    │       ├── MainActivity.kt      # MethodChannel：相册 / 分享 / 每日提醒
    │       └── ReminderReceiver.kt  # 闹钟调度、通知、开机恢复
    └── lib/
        ├── main.dart                # 入口、主题模式、兴趣引导、底部悬浮 Tab 栏
        ├── theme/x_theme.dart       # Apple HIG 语义色与字号 token
        ├── models/repo_item.dart    # 数据模型（预翻译、成长数据、本地 WebP 字段）
        ├── services/
        │   ├── repo_service.dart    # 榜单 / 发现流 / GitHub 搜索分页 / 磁盘缓存 / 仓库详情与 README
        │   ├── translation_service.dart  # 端上翻译、持久化缓存与清理
        │   ├── bookmark_service.dart     # 本地收藏
        │   └── settings_service.dart     # 主题 / 兴趣 / 隐藏 / 已读 / 搜索历史 / 提醒
        ├── pages/
        │   ├── discover_page.dart   # 发现流 + 搜索（历史、热词、筛选、分页）
        │   ├── ranking_page.dart    # 趋势榜
        │   ├── top_stars_page.dart  # Star 总榜 Top 100
        │   ├── bookmarks_page.dart  # 收藏（搜索 / 语言筛选 / 导出 Markdown）
        │   ├── profile_page.dart    # 我的（外观、提醒、缓存、关于）
        │   └── detail_page.dart     # 详情页 + README 翻译 + 元信息 + 分享入口
        ├── widgets/
        │   ├── large_title_bar.dart # 自定义大标题栏（滚动收起动效）
        │   ├── glass_widgets.dart   # GlassPanel / SurfaceCard
        │   ├── repo_card.dart       # 信息流卡片
        │   ├── smart_image.dart     # 多候选图片自动降级
        │   ├── translatable_text.dart # 预翻译直出 + 原文切换
        │   ├── share_poster.dart    # 分享海报预览与生成
        │   ├── interest_sheet.dart  # 兴趣选择底部弹窗
        │   └── skeleton.dart        # 骨架屏
        └── utils/
            ├── image_url_helper.dart  # CDN 候选 URL 生成
            ├── readme_translator.dart # README 占位符保护与还原（Dart 端）
            └── native_bridge.dart     # MethodChannel 封装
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

> 未配置远程地址或断网时，App 会自动加载磁盘缓存或打包在 `assets/data/daily.json` 中的离线数据。

### 2. 更新数据

**方式 A：GitHub Actions（推荐）**

1. 将仓库推送到 GitHub，进入 **Actions** 标签页，手动运行一次 `Update GitHub Trending Data`，生成 `readme_zh`、`history.json`、`hot_keywords` 与成长数据；
2. 之后每天北京时间 09:00 自动更新：`data/` 以单个滚动提交强制推送到 `data` 分支（历史始终只有 1 个提交），主分支只提交 `app/assets/data/daily.json`。

**方式 B：本地运行爬虫**

```bash
pip install -r scraper/requirements.txt
python scraper/fetch_trending.py
```

脚本会在本地生成 `data/`（已加入 `.gitignore`）下的 JSON、WebP、README 与缓存文件，并同步更新 `app/assets/data/daily.json`。

### 3. 部署 Web 版（可选）

1. 仓库 **Settings → Pages → Build and deployment → Source** 选择 **GitHub Actions**；
2. 推送 `app/` 改动或手动运行 `Deploy Flutter Web to GitHub Pages` 工作流；
3. 部署完成后访问 `https://<用户名>.github.io/GitGet/`（工作流会自动按仓库名设置 `--base-href`）。

### 4. 换成自己的仓库地址

项目默认指向 `imposity/GitGet`，Fork 或改名后请同步修改：

- `app/lib/utils/image_url_helper.dart` → `cdnBases`、`rawDataBase`
- `app/lib/services/repo_service.dart` → `remoteBaseUrls`
- `app/lib/pages/profile_page.dart` → 项目主页链接（可选）

## 🧪 测试与质量

```bash
cd app
flutter analyze
flutter test
```

- `flutter analyze`：无 error / warning（仅 Flutter 3.50 自带的 `material` / `cupertino` 弃用提示）
- `flutter test`：7 项全部通过
  - `test/repo_item_test.dart`：预翻译、成长数据与本地 WebP 字段解析、CDN 候选地址
  - `test/readme_translator_test.dart`：代码 / 命令 / 链接 / HTML 保护与还原、中文跳过、占位符丢失保护、分块
  - `test/widget_test.dart`：首页渲染、大标题栏滚动收起与点击回顶
- 真机验证（Android 16）：兴趣引导、主题切换、每日提醒授权与闹钟取消、详情页元信息、海报保存到相册 / 系统分享、收藏筛选与导出、搜索热词与结果页

## ⚠️ 已知限制

- **GitHub 搜索限流**：未登录状态下 Search API 限制约 10 次/分钟，已通过 450ms 防抖、10 分钟缓存与本地回退缓解；触发限流时结果顶部会给出提示。
- **端上翻译额度**：Google Translate 在中国大陆网络通常不可达，会自动降级到 MyMemory（免费额度有限）；翻译结果已持久化缓存，长 README 首次打开可能需要数秒。预翻译的 README 只覆盖榜单条目，搜索结果与「加载全文」仍依赖端上翻译。
- **README 长度**：榜单数据仅预抓取并预翻译 README 前 3500 字符；详情页可点击「加载全文」按需拉取完整 README（最多 12000 字符）。
- **每日提醒精度**：使用非精确闹钟（`setInexactRepeating`）以规避精确闹钟权限，系统省电策略下可能延后数分钟触发；iOS 与 Web 暂未实现本地通知。
- **尚未实现**：Android 桌面小组件（AppWidget）、GitHub OAuth 登录与直接 Star 仓库（目前 Star 需跳转 GitHub）。
- **数据时效**：榜单数据随 GitHub Actions 每日更新一次，发现流下拉刷新会尝试实时请求 GitHub Search API 获取新项目。

## 🙏 致谢

- [Flutter](https://flutter.dev) · [flutter_markdown](https://pub.dev/packages/flutter_markdown) · [cached_network_image](https://pub.dev/packages/cached_network_image) · [url_launcher](https://pub.dev/packages/url_launcher) · [shared_preferences](https://pub.dev/packages/shared_preferences)
- [jsDelivr](https://www.jsdelivr.com/) · [wsrv.nl](https://wsrv.nl/) · [MyMemory](https://mymemory.translated.net/) · [GitHub Trending](https://github.com/trending)
- 界面设计参考 Apple Human Interface Guidelines

---

<p align="center"><sub>如果这个项目对你有帮助，欢迎点一个 ⭐ Star 支持一下～</sub></p>
