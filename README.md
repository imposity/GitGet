# GitGet

像刷小红书一样刷每日 GitHub 开源精品项目（Flutter + GitHub Actions + 静态 JSON 仓库）。

## 目录结构

```text
D:\gitget
├── .github/workflows/update_trending.yml  # 每日定时抓取并提交 JSON 的 GitHub Actions
├── scraper/
│   ├── fetch_trending.py                  # Python 抓取 GitHub Trending + README 提图脚本
│   └── requirements.txt
├── data/
│   ├── daily.json                         # 日榜静态数据
│   ├── weekly.json                        # 周榜静态数据
│   ├── monthly.json                       # 月榜静态数据
│   └── meta.json                          # 更新时间与统计信息
└── app/                                   # Flutter 移动端源码
    ├── assets/data/daily.json             # 离线兜底数据
    ├── pubspec.yaml
    └── lib/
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
