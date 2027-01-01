import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/github_service.dart';
import '../theme/x_theme.dart';

/// Bottom sheet that runs the GitHub Device Flow: requests a user code,
/// shows it, opens the browser and waits for approval.
class GithubConnectSheet extends StatefulWidget {
  final GithubService service;

  const GithubConnectSheet({super.key, required this.service});

  static Future<GithubUser?> show(
    BuildContext context,
    GithubService service,
  ) {
    return showModalBottomSheet<GithubUser>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => GithubConnectSheet(service: service),
    );
  }

  @override
  State<GithubConnectSheet> createState() => _GithubConnectSheetState();
}

class _GithubConnectSheetState extends State<GithubConnectSheet> {
  final TextEditingController _clientIdController = TextEditingController();

  GithubDeviceCode? _code;
  bool _starting = true;
  bool _polling = false;
  String? _error;
  GithubErrorKind? _errorKind;
  bool _openFailed = false;
  bool _savingClientId = false;

  @override
  void initState() {
    super.initState();
    _clientIdController.text = widget.service.effectiveClientId;
    _start();
  }

  @override
  void dispose() {
    widget.service.cancelDeviceFlow();
    _clientIdController.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _starting = true;
      _polling = false;
      _code = null;
      _error = null;
      _errorKind = null;
      _openFailed = false;
    });
    if (!widget.service.isConfigured) {
      setState(() {
        _starting = false;
        _errorKind = GithubErrorKind.notConfigured;
      });
      return;
    }
    try {
      final code = await widget.service.requestDeviceCode();
      if (!mounted) return;
      setState(() {
        _code = code;
        _starting = false;
        _polling = true;
      });
      unawaited(_poll(code));
    } on GithubException catch (e) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _error = e.message;
        _errorKind = e.kind;
      });
    }
  }

  Future<void> _poll(GithubDeviceCode code) async {
    try {
      final user = await widget.service.pollForToken(code);
      if (!mounted) return;
      Navigator.of(context).pop(user);
    } on GithubException catch (e) {
      if (!mounted || e.kind == GithubErrorKind.cancelled) return;
      setState(() {
        _polling = false;
        _error = e.message;
        _errorKind = e.kind;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _polling = false;
        _error = '授权失败，请重试';
        _errorKind = GithubErrorKind.unknown;
      });
    }
  }

  Future<void> _saveClientId() async {
    final value = _clientIdController.text.trim();
    if (value.isEmpty) return;
    setState(() => _savingClientId = true);
    await widget.service.setClientIdOverride(value);
    if (!mounted) return;
    setState(() => _savingClientId = false);
    await _start();
  }

  Future<void> _copyAndOpen() async {
    final code = _code;
    if (code == null) return;
    await Clipboard.setData(ClipboardData(text: code.userCode));
    if (!mounted) return;
    var launched = false;
    try {
      launched = await launchUrl(
        Uri.parse(code.verificationUri),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      launched = false;
    }
    if (!mounted) return;
    if (!launched) setState(() => _openFailed = true);
  }

  @override
  Widget build(BuildContext context) {
    final xc = XColors(Theme.of(context).brightness == Brightness.dark);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + bottomInset),
      decoration: BoxDecoration(
        color: xc.cell,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: SafeArea(
        top: false,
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
            const SizedBox(height: 14),
            Row(
              children: [
                Text(
                  '连接 GitHub',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    color: xc.textPrimary,
                  ),
                ),
                const Spacer(),
                Semantics(
                  button: true,
                  label: '关闭',
                  child: GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    behavior: HitTestBehavior.opaque,
                    child: SizedBox(
                      width: 32,
                      height: 32,
                      child: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: xc.textSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _buildBody(xc),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(XColors xc) {
    if (_errorKind == GithubErrorKind.notConfigured && !_starting) {
      return _buildSetup(xc);
    }
    if (_starting) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 34),
        child: Column(
          children: [
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: xc.textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              '正在向 GitHub 申请授权码…',
              style: TextStyle(fontSize: 14, color: xc.textSecondary),
            ),
          ],
        ),
      );
    }
    final code = _code;
    if (code == null) {
      return _buildError(xc, _error ?? '授权失败，请重试');
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '在浏览器中打开 GitHub，输入下面的代码完成授权',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            height: 1.4,
            color: xc.textSecondary,
          ),
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
          decoration: BoxDecoration(
            color: xc.fill,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                code.userCode,
                style: TextStyle(
                  fontSize: 30,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2.5,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: xc.textPrimary,
                ),
              ),
              const SizedBox(width: 6),
              Semantics(
                button: true,
                label: '复制代码',
                child: GestureDetector(
                  onTap: () async {
                    await Clipboard.setData(
                      ClipboardData(text: code.userCode),
                    );
                    if (!mounted) return;
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          behavior: SnackBarBehavior.floating,
                          backgroundColor: xc.cell,
                          elevation: 0,
                          duration: const Duration(seconds: 2),
                          content: Text(
                            '已复制授权码',
                            style: TextStyle(color: xc.textPrimary),
                          ),
                        ),
                      );
                  },
                  behavior: HitTestBehavior.opaque,
                  child: SizedBox(
                    width: 34,
                    height: 34,
                    child: Icon(
                      Icons.copy_rounded,
                      size: 17,
                      color: xc.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 46,
          child: FilledButton(
            onPressed: _copyAndOpen,
            style: FilledButton.styleFrom(
              backgroundColor: xc.accent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text(
              '复制代码并打开 GitHub',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
        ),
        if (_openFailed) ...[
          const SizedBox(height: 8),
          Text(
            '无法打开浏览器，请手动访问 ${code.verificationUri}',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: xc.orange),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: xc.red),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _start,
            child: Text('重新获取授权码', style: TextStyle(color: xc.accent)),
          ),
        ] else ...[
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_polling)
                SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.6,
                    color: xc.textTertiary,
                  ),
                ),
              if (_polling) const SizedBox(width: 8),
              Text(
                _polling ? '等待授权，完成后会自动继续' : '未在等待授权',
                style: TextStyle(fontSize: 12.5, color: xc.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              '取消',
              style: TextStyle(fontSize: 14, color: xc.textSecondary),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildError(XColors xc, String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline_rounded, size: 34, color: xc.orange),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              height: 1.45,
              color: xc.textPrimary,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  '关闭',
                  style: TextStyle(color: xc.textSecondary),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _start,
                style: FilledButton.styleFrom(
                  backgroundColor: xc.accent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('重试'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Fallback used until an OAuth App client id is baked into the build.
  Widget _buildSetup(XColors xc) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '还没有配置 GitHub OAuth App。请先在 GitHub 网页创建应用并开启 Device Flow，然后填入 Client ID：',
          style: TextStyle(
            fontSize: 14,
            height: 1.45,
            color: xc.textSecondary,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: xc.fill,
            borderRadius: BorderRadius.circular(12),
          ),
          child: TextField(
            controller: _clientIdController,
            autocorrect: false,
            style: TextStyle(fontSize: 15, color: xc.textPrimary),
            decoration: InputDecoration(
              isDense: true,
              border: InputBorder.none,
              hintText: 'Client ID，例如 Ov23li…',
              hintStyle: TextStyle(
                fontSize: 14,
                color: xc.textSecondary.withValues(alpha: 0.75),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          height: 46,
          child: FilledButton(
            onPressed: _savingClientId ? null : _saveClientId,
            style: FilledButton.styleFrom(
              backgroundColor: xc.accent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text(
              '保存并继续',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }
}
