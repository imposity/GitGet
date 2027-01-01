import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/github_service.dart';
import '../services/repo_service.dart';
import '../services/settings_service.dart';
import '../services/translation_service.dart';
import '../theme/x_theme.dart';
import '../utils/native_bridge.dart';
import '../widgets/github_connect_sheet.dart';
import '../widgets/glass_widgets.dart';
import '../widgets/interest_sheet.dart';
import '../widgets/large_title_bar.dart';

class ProfilePage extends StatefulWidget {
  final SettingsService settingsService;
  final TranslationService translationService;
  final RepoService repoService;
  final GithubService githubService;

  const ProfilePage({
    super.key,
    required this.settingsService,
    required this.translationService,
    required this.repoService,
    required this.githubService,
  });

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  Map<String, dynamic>? _meta;
  bool _loadingMeta = true;

  @override
  void initState() {
    super.initState();
    _loadMeta();
  }

  Future<void> _loadMeta() async {
    final meta = await widget.repoService.fetchMeta();
    if (!mounted) return;
    setState(() {
      _meta = meta;
      _loadingMeta = false;
    });
  }

  void _snack(String message) {
    final xc = XColors(Theme.of(context).brightness == Brightness.dark);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: xc.cell,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          duration: const Duration(seconds: 2),
          content: Text(message, style: TextStyle(color: xc.textPrimary)),
        ),
      );
  }

  Future<void> _toggleReminder(bool value) async {
    final ok = await NativeBridge.setDailyReminder(
      enabled: value,
      hour: 9,
      minute: 0,
    );
    if (!mounted) return;
    if (ok) {
      await widget.settingsService.setDailyReminder(value);
      _snack(value ? '已开启每日 09:00 热榜提醒' : '已关闭每日提醒');
    } else {
      _snack('当前平台暂不支持本地通知');
    }
  }

  Future<void> _connectGithub() async {
    final user = await GithubConnectSheet.show(
      context,
      widget.githubService,
    );
    if (!mounted || user == null) return;
    _snack(
      user.login.isEmpty ? '已连接 GitHub' : '已连接 GitHub @${user.login}',
    );
  }

  Future<void> _disconnectGithub() async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: const Text('断开 GitHub 连接'),
        content: const Text('断开后将不再同步收藏到 GitHub Star，本地收藏会保留。'),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('断开'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.githubService.signOut();
    if (!mounted) return;
    _snack('已断开 GitHub 连接');
  }

  Future<void> _showHiddenManager() async {
    final settings = widget.settingsService;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final xc = XColors(isDark);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final hidden = settings.hiddenIds.toList();
            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.6,
              ),
              padding: EdgeInsets.fromLTRB(
                20,
                18,
                20,
                18 + MediaQuery.of(context).padding.bottom,
              ),
              decoration: BoxDecoration(
                color: xc.cell,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(26)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: xc.separator,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Text(
                        '已隐藏的项目',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          color: xc.textPrimary,
                        ),
                      ),
                      const Spacer(),
                      if (hidden.isNotEmpty)
                        TextButton(
                          onPressed: () async {
                            await settings.clearHidden();
                            setSheetState(() {});
                          },
                          child: Text(
                            '全部恢复',
                            style: TextStyle(color: xc.accent),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (hidden.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Text(
                        '没有被隐藏的项目',
                        style: TextStyle(fontSize: 15, color: xc.textSecondary),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: hidden.length,
                        separatorBuilder: (_, __) => Divider(
                          height: 0.5,
                          thickness: 0.5,
                          color: xc.separator,
                        ),
                        itemBuilder: (context, index) {
                          final id = hidden[index];
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    id,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 15,
                                      color: xc.textPrimary,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () async {
                                    await settings.unhideRepo(id);
                                    setSheetState(() {});
                                  },
                                  child: Text(
                                    '恢复',
                                    style: TextStyle(color: xc.accent),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
    if (mounted) setState(() {});
  }

  Future<void> _confirmClear(
    String title,
    String message,
    Future<void> Function() action,
  ) async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('清除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await action();
    if (!mounted) return;
    setState(() {});
    _snack('$title完成');
  }

  String _formatUpdatedAt() {
    final raw = _meta?['updated_at']?.toString();
    if (raw == null || raw.isEmpty) return '未知';
    final dt = DateTime.tryParse(raw)?.toLocal();
    if (dt == null) return raw;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final xc = XColors(isDark);
    final settings = widget.settingsService;

    return AnimatedBuilder(
      animation: Listenable.merge([
        settings,
        widget.translationService,
        widget.githubService,
      ]),
      builder: (context, _) {
        return CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            const LargeTitleBar(),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 128),
              sliver: SliverList.list(
                children: [
                  _sectionLabel(xc, 'GitHub 账号'),
                  _buildGithubCard(xc),
                  const SizedBox(height: 18),
                  _sectionLabel(xc, '兴趣偏好'),
                  SurfaceCard(
                    padding: EdgeInsets.zero,
                    child: _row(
                      xc,
                      icon: Icons.interests_outlined,
                      title: '感兴趣的方向',
                      subtitle: settings.interests.isEmpty
                          ? '未设置，选择后优先推荐对应方向'
                          : settings.interests.join(' · '),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: xc.textTertiary,
                      ),
                      onTap: () => InterestSheet.show(context, settings),
                    ),
                  ),
                  const SizedBox(height: 18),
                  _sectionLabel(xc, '外观与显示'),
                  SurfaceCard(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: Row(
                            children: [
                              Icon(
                                Icons.contrast_rounded,
                                size: 19,
                                color: xc.textSecondary,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                '外观',
                                style: TextStyle(
                                  fontSize: 15,
                                  color: xc.textPrimary,
                                ),
                              ),
                              const Spacer(),
                              _themeSelector(xc, settings),
                            ],
                          ),
                        ),
                        Divider(height: 0.5, color: xc.separator),
                        _switchRow(
                          xc,
                          icon: Icons.translate_rounded,
                          title: '默认显示原文',
                          subtitle: '简介与 README 优先展示英文原文',
                          value: settings.preferOriginal,
                          onChanged: (v) => settings.setPreferOriginal(v),
                        ),
                        Divider(height: 0.5, color: xc.separator),
                        _switchRow(
                          xc,
                          icon: Icons.notifications_none_rounded,
                          title: '每日热榜提醒',
                          subtitle: '每天 09:00 提醒查看今日 GitHub 热榜',
                          value: settings.dailyReminder,
                          onChanged: _toggleReminder,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  _sectionLabel(xc, '数据与缓存'),
                  SurfaceCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        _row(
                          xc,
                          icon: Icons.translate_rounded,
                          title: '清除翻译缓存',
                          trailing: Text(
                            '${widget.translationService.cachedCount} 条',
                            style: TextStyle(
                              fontSize: 14,
                              color: xc.textSecondary,
                            ),
                          ),
                          onTap: () => _confirmClear(
                            '清除翻译缓存',
                            '将删除本地保存的简介与 README 译文，下次打开需重新翻译。',
                            () => widget.translationService.clearCache(),
                          ),
                        ),
                        Divider(
                          height: 0.5,
                          thickness: 0.5,
                          indent: 46,
                          color: xc.separator,
                        ),
                        _row(
                          xc,
                          icon: Icons.history_rounded,
                          title: '清除搜索历史',
                          trailing: Text(
                            '${settings.searchHistory.length} 条',
                            style: TextStyle(
                              fontSize: 14,
                              color: xc.textSecondary,
                            ),
                          ),
                          onTap: () async {
                            await settings.clearSearchHistory();
                            if (mounted) setState(() {});
                          },
                        ),
                        Divider(
                          height: 0.5,
                          thickness: 0.5,
                          indent: 46,
                          color: xc.separator,
                        ),
                        _row(
                          xc,
                          icon: Icons.visibility_off_outlined,
                          title: '已隐藏的项目',
                          trailing: Text(
                            '${settings.hiddenIds.length} 个',
                            style: TextStyle(
                              fontSize: 14,
                              color: xc.textSecondary,
                            ),
                          ),
                          onTap: _showHiddenManager,
                        ),
                        Divider(
                          height: 0.5,
                          thickness: 0.5,
                          indent: 46,
                          color: xc.separator,
                        ),
                        _row(
                          xc,
                          icon: Icons.cleaning_services_outlined,
                          title: '清除本地榜单缓存',
                          trailing: Text(
                            '重新从 CDN 拉取',
                            style: TextStyle(
                              fontSize: 14,
                              color: xc.textSecondary,
                            ),
                          ),
                          onTap: () => _confirmClear(
                            '清除本地榜单缓存',
                            '将删除离线缓存与内存缓存，下次打开重新从 CDN 拉取数据。',
                            () => widget.repoService.clearLocalCaches(),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  _sectionLabel(xc, '关于'),
                  SurfaceCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        _row(
                          xc,
                          icon: Icons.info_outline_rounded,
                          title: '版本',
                          trailing: Text(
                            '1.0.0',
                            style: TextStyle(
                              fontSize: 14,
                              color: xc.textSecondary,
                            ),
                          ),
                        ),
                        Divider(
                          height: 0.5,
                          thickness: 0.5,
                          indent: 46,
                          color: xc.separator,
                        ),
                        _row(
                          xc,
                          icon: Icons.update_rounded,
                          title: '数据更新时间',
                          trailing: _loadingMeta
                              ? CupertinoActivityIndicator(
                                  radius: 7,
                                  color: xc.textSecondary,
                                )
                              : Text(
                                  _formatUpdatedAt(),
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: xc.textSecondary,
                                  ),
                                ),
                        ),
                        Divider(
                          height: 0.5,
                          thickness: 0.5,
                          indent: 46,
                          color: xc.separator,
                        ),
                        _row(
                          xc,
                          icon: Icons.code_rounded,
                          title: '项目主页',
                          trailing: Icon(
                            Icons.open_in_new_rounded,
                            size: 16,
                            color: xc.textTertiary,
                          ),
                          onTap: () {
                            launchUrl(
                              Uri.parse('https://github.com/imposity/GitGet'),
                              mode: LaunchMode.externalApplication,
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  String _githubStatus(GithubService gh) {
    if (gh.authExpired) return '登录已失效，请重新连接';
    if (gh.isSyncing) {
      return gh.pendingCount > 0 ? '正在同步 ${gh.pendingCount} 个 Star…' : '正在同步…';
    }
    if (gh.pendingCount > 0) {
      return gh.lastError == null
          ? '${gh.pendingCount} 个 Star 待同步'
          : '${gh.pendingCount} 个 Star 待同步 · ${gh.lastError}';
    }
    if (gh.lastError != null) return gh.lastError!;
    return gh.autoSync ? '已连接 · 自动同步已开启' : '已连接 · 自动同步已关闭';
  }

  Widget _githubAvatar(XColors xc, GithubUser? user, {double size = 42}) {
    final url = user?.avatarUrl;
    final fallback = _githubAvatarFallback(xc, user, size: size);
    if (url == null || url.isEmpty) return fallback;
    // avatars.githubusercontent.com can be slow or blocked; keep the letter
    // fallback visible underneath until the image actually has a frame.
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            fallback,
            Image.network(
              url,
              fit: BoxFit.cover,
              frameBuilder: (_, child, frame, __) =>
                  frame == null ? const SizedBox.shrink() : child,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _githubAvatarFallback(
    XColors xc,
    GithubUser? user, {
    double size = 42,
  }) {
    final login = user?.login ?? '';
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: xc.fill, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: login.isNotEmpty
          ? Text(
              login[0].toUpperCase(),
              style: TextStyle(
                fontSize: size * 0.42,
                fontWeight: FontWeight.w600,
                color: xc.textSecondary,
              ),
            )
          : Icon(
              Icons.code_rounded,
              size: size * 0.5,
              color: xc.textSecondary,
            ),
    );
  }

  Widget _actionCard(
    XColors xc, {
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return SurfaceCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: SizedBox(
          height: 50,
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGithubCard(XColors xc) {
    final gh = widget.githubService;
    final connected = gh.isConnected;
    final user = gh.user;
    if (!connected && !(gh.authExpired && user != null)) {
      return SurfaceCard(
        padding: EdgeInsets.zero,
        child: _row(
          xc,
          icon: Icons.link_rounded,
          title: '连接 GitHub',
          subtitle: '收藏项目自动 Star 到 GitHub 账号',
          trailing: Icon(
            Icons.chevron_right_rounded,
            color: xc.textTertiary,
          ),
          onTap: _connectGithub,
        ),
      );
    }
    final status = _githubStatus(gh);
    final statusColor =
        gh.authExpired || (gh.lastError != null && gh.pendingCount == 0)
            ? xc.orange
            : xc.textSecondary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SurfaceCard(
          padding: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                _githubAvatar(xc, user),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user != null && user.login.isNotEmpty
                            ? '@${user.login}'
                            : 'GitHub 账号',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: xc.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        status,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: statusColor,
                        ),
                      ),
                    ],
                  ),
                ),
                if (gh.isSyncing) ...[
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.6,
                      color: xc.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (connected) ...[
          const SizedBox(height: 10),
          SurfaceCard(
            padding: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: _switchRow(
                xc,
                icon: Icons.sync_rounded,
                title: '自动同步 Star',
                subtitle: '收藏时自动 Star 到 GitHub 账号',
                value: gh.autoSync,
                onChanged: (v) => gh.setAutoSync(v),
              ),
            ),
          ),
        ],
        const SizedBox(height: 10),
        _actionCard(
          xc,
          label: connected ? '断开 GitHub 连接' : '重新连接',
          color: connected ? xc.red : xc.accent,
          onTap: connected ? _disconnectGithub : _connectGithub,
        ),
      ],
    );
  }

  Widget _sectionLabel(XColors xc, String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: xc.textSecondary,
        ),
      ),
    );
  }

  Widget _row(
    XColors xc, {
    required IconData icon,
    required String title,
    String? subtitle,
    Widget? trailing,
    VoidCallback? onTap,
    Color? titleColor,
  }) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: [
          Icon(icon, size: 19, color: xc.textSecondary),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    color: titleColor ?? xc.textPrimary,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: xc.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            trailing,
          ],
        ],
      ),
    );
    if (onTap == null) return content;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: content,
    );
  }

  Widget _switchRow(
    XColors xc, {
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Icon(icon, size: 19, color: xc.textSecondary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: 15, color: xc.textPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 12.5, color: xc.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Transform.scale(
            scale: 0.85,
            child: Switch.adaptive(
              value: value,
              activeTrackColor: xc.green,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }

  Widget _themeSelector(XColors xc, SettingsService settings) {
    const options = [
      (ThemeMode.system, '自动'),
      (ThemeMode.light, '浅色'),
      (ThemeMode.dark, '深色'),
    ];
    return Container(
      height: 32,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: xc.fill,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (mode, label) in options)
            GestureDetector(
              onTap: () => settings.setThemeMode(mode),
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(horizontal: 11),
                alignment: Alignment.center,
                decoration: settings.themeMode == mode
                    ? BoxDecoration(
                        color:
                            xc.isDark ? const Color(0xFF636366) : Colors.white,
                        borderRadius: BorderRadius.circular(7),
                        boxShadow: xc.isDark
                            ? null
                            : [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.08),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1),
                                ),
                              ],
                      )
                    : null,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: settings.themeMode == mode
                        ? FontWeight.w600
                        : FontWeight.w500,
                    color: settings.themeMode == mode
                        ? xc.textPrimary
                        : xc.textSecondary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
