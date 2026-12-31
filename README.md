# GitGet

像刷小红书一样刷每日 GitHub 开源精品项目（Flutter + GitHub Actions + 静态 JSON 仓库）。

## 性能方案：翻译 + 图片压缩全部前置到 GitHub Actions

手机端打开 App 时不再请求任何翻译接口、也不下载原始大图，所有重活都在每天 09:00 的云端任务里完成：

1. **预翻译**：`scraper/fetch_trending.py` 在海外机器上调用翻译接口，把每个项目的英文简介翻译成中文写入 JSON 的 `description_zh` 字段；结果缓存在 `data/translation_cache.json`，重复项目不会重复翻译。App 直接渲染 `description_zh`，点击「已翻译 · 点击看原文」即可切换原文；只有没有预翻译的条目（如 GitHub Search 实时结果）才会走端上兜底翻译。
2. **头像 / 封面 / 画廊图 WebP 化**：脚本下载头像（96px，约 1~3 KB）、README 封面（宽 720px，约 10~30 KB）和最多 3 张画廊图，统一压缩成静态 WebP 提交到 `data/images/`。文件名带内容哈希（如 `cover-<repoHash>-<contentHash>.webp`），封面变更时自动换名，避免 CDN 缓存旧图。
3. **同源 CDN 分发**：JSON 与图片都通过 `cdn.jsdelivr.net/gh/<user>/GitGet@main/data` 拉取（App 内还配置了 `fastly.jsdelivr.net` 和 `raw.githubusercontent.com` 兜底），不再跨国回源 GitHub。
4. **零 API 费用**：翻译走免费接口，图片是仓库里的静态文件，GitHub Actions 与 jsDelivr 均免费。

App 端读取的 JSON 字段：

| 字段 | 说明 |
| --- | --- |
| `description_zh` | 预翻译的中文简介（可能为 `null`，此时回退原文） |
| `avatar_local` / `cover_local` | 相对 `data/` 的 WebP 路径，如 `images/covers/cover-xxx.webp` |
| `gallery_local` | 预压缩的画廊图路径列表（详情页轮播优先使用） |
| `cover_image` / `gallery` / `author_avatar` | 原始远程地址，作为 CDN 失败时的兜底 |

## 界面设计：Apple HIG 风格

整体视觉参考 `apple-design`（Apple Human Interface Guidelines）skill 重设计，核心规则：

- **两层结构**：内容层使用不透明分组背景（浅色 `#F2F2F7` / 深色 `#000000`）与纯色卡片（`#FFFFFF` / `#1C1C1E`），不再使用渐变光晕或卡片毛玻璃；玻璃模糊（`GlassPanel`）只用于底部 Tab 栏、顶部导航条、底部操作栏等悬浮功能层。
- **语义色**：系统蓝 `#007AFF`（深色 `#0A84FF`）作为唯一强调色（链接、选中 Tab、主按钮）；系统绿 `#34C759` 表示增长，橙色表示 Stars，红色表示收藏；文字与分隔线使用 iOS 的 label / secondaryLabel / tertiaryLabel / separator 层级。
- **字体阶梯**：遵循 iOS Dynamic Type：Large Title 34、Title 20、Headline 17、Body 15~16、Footnote 13、Caption 12，数字使用 tabular figures。
- **组件**：大标题滚动收起（`SliverAppBar.large`）、iOS 分段控件（今日/本周/本月）、圆角搜索框、inset grouped 榜单列表、16:9 圆角封面、44pt 触控目标。
- **外观**：跟随系统深浅色（`ThemeMode.system`），页面转场使用 iOS 风格的横向滑动与侧滑返回。
- **信息层级**：去掉原「认证徽章」等装饰性元素；翻译切换改为轻量文字链接；每屏只保留一个主操作按钮。

## 目录结构

```text
D:\gitget
├── .github/workflows/update_trending.yml  # 每日定时抓取并提交 JSON + WebP 的 GitHub Actions
├── scraper/
│   ├── fetch_trending.py                  # 抓取 Trending、预翻译、WebP 压缩与缓存
│   └── requirements.txt
├── data/
│   ├── daily.json                         # 日榜静态数据（含 description_zh 与本地图片路径）
│   ├── weekly.json                        # 周榜静态数据
│   ├── monthly.json                       # 月榜静态数据
│   ├── meta.json                          # 更新时间与统计信息
│   ├── translation_cache.json             # 翻译缓存（增量更新，避免重复调用接口）
│   ├── image_cache.json                   # 图片源地址 → WebP 文件映射缓存
│   └── images/                            # 压缩后的静态 WebP 图床
│       ├── avatars/  covers/  gallery/
└── app/                                   # Flutter 移动端源码
    ├── assets/data/daily.json             # 离线兜底数据
    ├── pubspec.yaml
    └── lib/
        ├── models/repo_item.dart          # 解析 description_zh / *_local 字段
        ├── utils/image_url_helper.dart    # CDN 优先 + 远程兜底的候选 URL 生成
        ├── widgets/smart_image.dart       # 多候选图片自动降级加载
        └── widgets/translatable_text.dart # 预翻译直出 + 原文切换
```

## 快速部署与运行指南

### 1. 部署 GitHub Actions 免费云端数据源
1. 在 GitHub 上创建一个名为 `gitget` 的**公开仓库**。
2. 在 `D:\gitget` 目录下初始化并推送代码：
   ```bash
   cd D:\gitget
   git init
   git add .
   git commit -m "init: gitget project"
   git branch -M main
   git remote add origin https://github.com/<你的用户名>/gitget.git
   git push -u origin main
   ```
3. 打开 GitHub 仓库页面的 **Actions** 标签页，手动运行一次 `Update GitHub Trending Data` 验证定时任务（之后每天北京时间 09:00 自动更新）。
4. 修改 `app/lib/services/repo_service.dart` 中的 `remoteBaseUrl`，把 `YOUR_GITHUB_USERNAME` 换成你的 GitHub 用户名（也可使用 jsDelivr 加速：`https://cdn.jsdelivr.net/gh/<你的用户名>/gitget@main/data`）。

### 2. 运行 Flutter 移动端
> 当前环境检测到尚未安装 Flutter SDK，请先安装 [Flutter SDK](https://docs.flutter.dev/get-started/install/windows) 并配置到系统 `PATH`。

安装好 Flutter 后，在 `D:\gitget\app` 目录执行：
```bash
cd D:\gitget\app
flutter create . --project-name gitget
flutter pub get
flutter run
```
（未配置远程 URL 或无网络时，App 会自动加载打包在 `assets/data/daily.json` 中的离线数据，答辩演示无忧。）
