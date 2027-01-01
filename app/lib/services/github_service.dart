import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config/github_oauth.dart';
import '../utils/native_bridge.dart';

/// Persists the access token. On Android this is backed by the Keystore
/// (AES-GCM); tests inject [InMemorySecretStore].
abstract class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class NativeSecretStore implements SecretStore {
  const NativeSecretStore();

  @override
  Future<String?> read(String key) => NativeBridge.readSecret(key);

  @override
  Future<void> write(String key, String value) async {
    await NativeBridge.saveSecret(key, value);
  }

  @override
  Future<void> delete(String key) async {
    await NativeBridge.deleteSecret(key);
  }
}

class InMemorySecretStore implements SecretStore {
  final Map<String, String> _values = {};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async => _values[key] = value;

  @override
  Future<void> delete(String key) async => _values.remove(key);
}

class GithubDeviceCode {
  final String deviceCode;
  final String userCode;
  final String verificationUri;
  final int expiresIn;
  final int interval;

  const GithubDeviceCode({
    required this.deviceCode,
    required this.userCode,
    required this.verificationUri,
    required this.expiresIn,
    required this.interval,
  });
}

class GithubUser {
  final String login;
  final String? name;
  final String? avatarUrl;

  const GithubUser({required this.login, this.name, this.avatarUrl});

  Map<String, dynamic> toJson() => {
        'login': login,
        'name': name,
        'avatar_url': avatarUrl,
      };

  factory GithubUser.fromJson(Map<String, dynamic> json) => GithubUser(
        login: json['login']?.toString() ?? '',
        name: json['name']?.toString(),
        avatarUrl: json['avatar_url']?.toString(),
      );
}

enum GithubErrorKind {
  notConfigured,
  network,
  cancelled,
  expired,
  denied,
  unauthorized,
  forbidden,
  rateLimited,
  notFound,
  badRequest,
  unknown,
}

class GithubException implements Exception {
  final GithubErrorKind kind;
  final String message;
  final int? statusCode;
  final int? retryAfterSeconds;

  const GithubException(
    this.kind,
    this.message, {
    this.statusCode,
    this.retryAfterSeconds,
  });

  @override
  String toString() => message;
}

class GithubPendingOp {
  final String action; // 'star' or 'unstar'
  final String fullName;
  int attempts;

  GithubPendingOp({
    required this.action,
    required this.fullName,
    this.attempts = 0,
  });

  Map<String, dynamic> toJson() => {
        'action': action,
        'fullName': fullName,
        'attempts': attempts,
      };

  static GithubPendingOp? tryParse(String raw) {
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final action = map['action']?.toString();
      final fullName = map['fullName']?.toString();
      if ((action != 'star' && action != 'unstar') ||
          fullName == null ||
          fullName.isEmpty) {
        return null;
      }
      return GithubPendingOp(
        action: action!,
        fullName: fullName,
        attempts: (map['attempts'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return null;
    }
  }
}

/// GitHub Device Flow login plus a persisted, idempotent queue that mirrors
/// local bookmarks to the signed-in user's GitHub stars.
class GithubService extends ChangeNotifier {
  static const _kTokenKey = 'github_access_token';
  static const _kUser = 'gitget_github_user_v1';
  static const _kPending = 'gitget_github_pending_v1';
  static const _kAutoSync = 'gitget_github_autosync_v1';
  static const _kClientIdOverride = 'gitget_github_client_id_v1';

  static const Duration _timeout = Duration(seconds: 12);

  /// github.com (OAuth endpoints) is slow on some networks; give the device
  /// flow requests more room than regular API calls.
  static const Duration _authTimeout = Duration(seconds: 30);
  static const int _maxAttempts = 6;

  final http.Client _client;
  final SecretStore _secretStore;
  final String _configuredClientId;

  String? _clientIdOverride;
  String? _token;
  GithubUser? _user;
  bool _loaded = false;
  bool _autoSync = true;
  bool _syncing = false;
  bool _authExpired = false;
  String? _lastError;
  final List<GithubPendingOp> _pending = [];
  int _flowGeneration = 0;
  bool _draining = false;
  int _nextAttemptAtMs = 0;
  Timer? _retryTimer;

  GithubService({
    http.Client? client,
    SecretStore secretStore = const NativeSecretStore(),
    String clientId = GithubOAuthConfig.clientId,
  })  : _client = client ?? http.Client(),
        _secretStore = secretStore,
        _configuredClientId = clientId;

  bool get isLoaded => _loaded;
  bool get isConnected => _token != null && _token!.isNotEmpty;
  GithubUser? get user => _user;
  bool get autoSync => _autoSync;
  bool get isSyncing => _syncing;
  bool get authExpired => _authExpired;
  String? get lastError => _lastError;
  int get pendingCount => _pending.length;

  String get effectiveClientId {
    final configured = _configuredClientId.trim();
    if (configured.isNotEmpty) return configured;
    return (_clientIdOverride ?? '').trim();
  }

  bool get isConfigured => effectiveClientId.isNotEmpty;

  /// Dev fallback: lets the client id be pasted at runtime while the OAuth
  /// App has not been baked into the build yet.
  Future<void> setClientIdOverride(String value) async {
    final trimmed = value.trim();
    _clientIdOverride = trimmed.isEmpty ? null : trimmed;
    final prefs = await SharedPreferences.getInstance();
    if (_clientIdOverride == null) {
      await prefs.remove(_kClientIdOverride);
    } else {
      await prefs.setString(_kClientIdOverride, _clientIdOverride!);
    }
    notifyListeners();
  }

  Future<void> init() async {
    if (_loaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _autoSync = prefs.getBool(_kAutoSync) ?? true;
      _clientIdOverride = prefs.getString(_kClientIdOverride);
      final rawUser = prefs.getString(_kUser);
      if (rawUser != null) {
        try {
          _user = GithubUser.fromJson(
            jsonDecode(rawUser) as Map<String, dynamic>,
          );
        } catch (_) {
          _user = null;
        }
      }
      final rawPending = prefs.getStringList(_kPending) ?? const [];
      for (final raw in rawPending) {
        final op = GithubPendingOp.tryParse(raw);
        if (op != null) _pending.add(op);
      }
      _token = await _secretStore.read(_kTokenKey);
    } catch (_) {
      // Ignore unreadable storage; the user can sign in again.
    }
    _loaded = true;
    notifyListeners();
    if (isConnected) {
      unawaited(refreshUser());
      unawaited(_drainQueue());
    }
  }

  Future<void> setAutoSync(bool value) async {
    _autoSync = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAutoSync, value);
    if (value && isConnected && _pending.isNotEmpty) {
      unawaited(_drainQueue());
    }
  }

  // ---------------------------------------------------------------------------
  // Device Flow
  // ---------------------------------------------------------------------------

  /// Step 1: ask GitHub for a device code + user code to show in the UI.
  Future<GithubDeviceCode> requestDeviceCode() async {
    if (!isConfigured) {
      throw const GithubException(
        GithubErrorKind.notConfigured,
        '尚未配置 GitHub OAuth App 的 client_id',
      );
    }
    final resp = await _postForm(GithubOAuthConfig.deviceCodeUrl, {
      'client_id': effectiveClientId,
      'scope': GithubOAuthConfig.scope,
    });
    final map = _decodeJson(resp.body);
    if (resp.statusCode != 200 || map['error'] != null) {
      throw _deviceError(resp.statusCode, map);
    }
    final deviceCode = map['device_code']?.toString() ?? '';
    final userCode = map['user_code']?.toString() ?? '';
    if (deviceCode.isEmpty || userCode.isEmpty) {
      throw GithubException(
        GithubErrorKind.unknown,
        'GitHub 返回了无法识别的授权响应',
        statusCode: resp.statusCode,
      );
    }
    return GithubDeviceCode(
      deviceCode: deviceCode,
      userCode: userCode,
      verificationUri: map['verification_uri']?.toString() ??
          GithubOAuthConfig.verificationUrl,
      expiresIn: (map['expires_in'] as num?)?.toInt() ?? 900,
      interval: (map['interval'] as num?)?.toInt() ?? 5,
    );
  }

  /// Step 2: poll until the user approves the code in the browser.
  Future<GithubUser?> pollForToken(GithubDeviceCode code) async {
    final generation = ++_flowGeneration;
    var interval = code.interval < 0 ? 1 : code.interval;
    var networkFailures = 0;
    final expiresIn = code.expiresIn > 0 ? code.expiresIn : 900;
    final deadline = DateTime.now().add(Duration(seconds: expiresIn));

    while (true) {
      if (generation != _flowGeneration) {
        throw const GithubException(GithubErrorKind.cancelled, '已取消授权');
      }
      if (DateTime.now().isAfter(deadline)) {
        throw const GithubException(
          GithubErrorKind.expired,
          '授权码已过期，请重新获取',
        );
      }
      if (interval > 0) {
        await Future<void>.delayed(Duration(seconds: interval));
      }
      if (generation != _flowGeneration) {
        throw const GithubException(GithubErrorKind.cancelled, '已取消授权');
      }

      http.Response resp;
      try {
        resp = await _postForm(GithubOAuthConfig.tokenUrl, {
          'client_id': effectiveClientId,
          'device_code': code.deviceCode,
          'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
        });
      } on GithubException {
        networkFailures++;
        if (networkFailures >= 3) rethrow;
        continue;
      }
      networkFailures = 0;

      final map = _decodeJson(resp.body);
      if (resp.statusCode != 200) {
        throw _deviceError(resp.statusCode, map);
      }
      final token = map['access_token']?.toString();
      if (token != null && token.isNotEmpty) {
        await _saveToken(token);
        final user = await refreshUser();
        unawaited(_drainQueue());
        return user;
      }
      final error = map['error']?.toString();
      switch (error) {
        case 'authorization_pending':
          continue;
        case 'slow_down':
          interval += 5;
          continue;
        case 'expired_token':
          throw const GithubException(
            GithubErrorKind.expired,
            '授权码已过期，请重新获取',
          );
        case 'access_denied':
          throw const GithubException(GithubErrorKind.denied, '你已取消授权');
        case 'incorrect_client_credentials':
          throw const GithubException(
            GithubErrorKind.badRequest,
            'client_id 无效，请检查 OAuth App 配置',
          );
        case 'device_flow_disabled':
          throw const GithubException(
            GithubErrorKind.badRequest,
            '该 OAuth App 未启用 Device Flow，请在 GitHub 设置中开启',
          );
        default:
          throw GithubException(
            GithubErrorKind.unknown,
            '授权失败：${map['error_description'] ?? error ?? '未知错误'}',
          );
      }
    }
  }

  /// Stops an in-flight [pollForToken] loop.
  void cancelDeviceFlow() {
    _flowGeneration++;
  }

  Future<void> signOut() async {
    _flowGeneration++;
    _retryTimer?.cancel();
    _retryTimer = null;
    _token = null;
    _user = null;
    _authExpired = false;
    _lastError = null;
    _pending.clear();
    _nextAttemptAtMs = 0;
    try {
      await _secretStore.delete(_kTokenKey);
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kUser);
      await prefs.remove(_kPending);
    } catch (_) {
      // Best effort cleanup.
    }
    notifyListeners();
  }

  Future<void> _saveToken(String token) async {
    _token = token;
    _authExpired = false;
    _lastError = null;
    try {
      await _secretStore.write(_kTokenKey, token);
    } catch (_) {
      // Keep the token in memory for this session even if storage fails.
    }
    notifyListeners();
  }

  Future<void> _handleUnauthorized() async {
    _token = null;
    _authExpired = true;
    _lastError = 'GitHub 登录已失效，请重新连接';
    try {
      await _secretStore.delete(_kTokenKey);
    } catch (_) {}
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Profile
  // ---------------------------------------------------------------------------

  Future<GithubUser?> refreshUser() async {
    if (!isConnected) return null;
    try {
      final resp = await _client
          .get(
            Uri.parse('${GithubOAuthConfig.apiBase}/user'),
            headers: _apiHeaders(),
          )
          .timeout(_timeout);
      if (resp.statusCode == 401) {
        await _handleUnauthorized();
        return null;
      }
      if (resp.statusCode != 200) return _user;
      final map = jsonDecode(resp.body) as Map<String, dynamic>;
      final user = GithubUser(
        login: map['login']?.toString() ?? '',
        name: map['name']?.toString(),
        avatarUrl: map['avatar_url']?.toString(),
      );
      _user = user;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kUser, jsonEncode(user.toJson()));
      notifyListeners();
      return user;
    } catch (_) {
      return _user;
    }
  }

  // ---------------------------------------------------------------------------
  // Star mirroring
  // ---------------------------------------------------------------------------

  /// Mirrors a local bookmark toggle to GitHub. `starred` true → PUT star,
  /// false → DELETE star. Safe to call when not connected (no-op).
  Future<void> syncBookmark(String fullName, bool starred) async {
    if (!isConnected || !_autoSync) return;
    final name = fullName.trim();
    if (name.isEmpty) return;
    _pending.removeWhere(
      (op) => op.fullName.toLowerCase() == name.toLowerCase(),
    );
    _pending.add(GithubPendingOp(
      action: starred ? 'star' : 'unstar',
      fullName: name,
    ));
    await _persistPending();
    notifyListeners();
    unawaited(_drainQueue());
  }

  /// Called on app resume to flush anything left in the queue.
  Future<void> syncPendingNow() async {
    if (!isConnected || _pending.isEmpty) return;
    if (DateTime.now().millisecondsSinceEpoch < _nextAttemptAtMs) return;
    await _drainQueue();
  }

  Future<void> _drainQueue() async {
    if (_draining || !isConnected || _pending.isEmpty) return;
    _draining = true;
    _syncing = true;
    notifyListeners();
    try {
      outer:
      while (_pending.isNotEmpty && isConnected) {
        final now = DateTime.now().millisecondsSinceEpoch;
        if (_nextAttemptAtMs > now) {
          _scheduleRetry(_nextAttemptAtMs - now);
          break;
        }
        final op = _pending.first;
        try {
          await _sendStarRequest(op);
          _pending.removeAt(0);
          _lastError = null;
          await _persistPending();
        } on GithubException catch (e) {
          switch (e.kind) {
            case GithubErrorKind.unauthorized:
              await _handleUnauthorized();
              break outer;
            case GithubErrorKind.rateLimited:
              _lastError = e.message;
              final waitMs = (e.retryAfterSeconds ?? 60) * 1000;
              _nextAttemptAtMs = DateTime.now().millisecondsSinceEpoch + waitMs;
              _scheduleRetry(waitMs);
              break outer;
            case GithubErrorKind.notFound:
            case GithubErrorKind.forbidden:
              _pending.removeAt(0);
              _lastError = e.message;
              await _persistPending();
              break;
            case GithubErrorKind.network:
              op.attempts++;
              _lastError = e.message;
              await _persistPending();
              if (op.attempts >= _maxAttempts) {
                _pending.removeAt(0);
                await _persistPending();
              } else {
                _scheduleRetry(_backoffMs(op.attempts));
              }
              break outer;
            default:
              _pending.removeAt(0);
              _lastError = e.message;
              await _persistPending();
              break;
          }
        }
      }
    } finally {
      _draining = false;
      _syncing = false;
      notifyListeners();
    }
  }

  Future<void> _sendStarRequest(GithubPendingOp op) async {
    final uri = Uri.parse(
      '${GithubOAuthConfig.apiBase}/user/starred/${op.fullName}',
    );
    http.Response resp;
    try {
      if (op.action == 'star') {
        resp = await _client.put(uri, headers: _apiHeaders()).timeout(_timeout);
      } else {
        resp =
            await _client.delete(uri, headers: _apiHeaders()).timeout(_timeout);
      }
    } catch (_) {
      throw const GithubException(
        GithubErrorKind.network,
        '网络不可用，Star 将在恢复后自动重试',
      );
    }
    final status = resp.statusCode;
    if (status == 204 || status == 304) return;
    if (status == 401) {
      throw const GithubException(
        GithubErrorKind.unauthorized,
        'GitHub 登录已失效，请重新连接',
        statusCode: 401,
      );
    }
    if (status == 403) {
      final remaining = resp.headers['x-ratelimit-remaining'];
      if (remaining == '0') {
        final reset = int.tryParse(resp.headers['x-ratelimit-reset'] ?? '');
        var wait = 60;
        if (reset != null) {
          final seconds = reset - DateTime.now().millisecondsSinceEpoch ~/ 1000;
          wait = seconds.clamp(30, 3600);
        }
        throw GithubException(
          GithubErrorKind.rateLimited,
          'GitHub API 限流，稍后自动重试',
          statusCode: 403,
          retryAfterSeconds: wait,
        );
      }
      throw const GithubException(
        GithubErrorKind.forbidden,
        '没有权限操作该仓库的 Star',
        statusCode: 403,
      );
    }
    if (status == 404) {
      throw const GithubException(
        GithubErrorKind.notFound,
        '仓库不存在或无权访问',
        statusCode: 404,
      );
    }
    throw GithubException(
      GithubErrorKind.unknown,
      'Star 同步失败（HTTP $status）',
      statusCode: status,
    );
  }

  int _backoffMs(int attempts) {
    const steps = [5, 15, 60, 180, 300];
    final index = (attempts - 1).clamp(0, steps.length - 1);
    return steps[index] * 1000;
  }

  void _scheduleRetry(int delayMs) {
    _retryTimer?.cancel();
    _retryTimer = Timer(Duration(milliseconds: delayMs), () {
      if (isConnected && _pending.isNotEmpty) {
        unawaited(_drainQueue());
      }
    });
  }

  Future<void> _persistPending() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = _pending.map((op) => jsonEncode(op.toJson())).toList();
      await prefs.setStringList(_kPending, encoded);
    } catch (_) {
      // Queue stays in memory even if persistence fails.
    }
  }

  Map<String, String> _apiHeaders() => {
        'Authorization': 'Bearer $_token',
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
        'User-Agent': 'GitGet',
      };

  Future<http.Response> _postForm(
    String url,
    Map<String, String> body,
  ) async {
    try {
      return await _client
          .post(
            Uri.parse(url),
            headers: const {
              'Accept': 'application/json',
              'Content-Type': 'application/x-www-form-urlencoded',
              'User-Agent': 'GitGet',
            },
            body: body,
          )
          .timeout(_authTimeout);
    } on TimeoutException {
      throw const GithubException(
        GithubErrorKind.network,
        '连接 GitHub 超时，请检查网络或加速器',
      );
    } catch (_) {
      throw const GithubException(
        GithubErrorKind.network,
        '无法连接 GitHub，请检查网络或加速器',
      );
    }
  }

  Map<String, dynamic> _decodeJson(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      // Fall through to empty map.
    }
    return const {};
  }

  GithubException _deviceError(int status, Map<String, dynamic> map) {
    final error = map['error']?.toString();
    final description = map['error_description']?.toString();
    if (error == 'device_flow_disabled') {
      return const GithubException(
        GithubErrorKind.badRequest,
        '该 OAuth App 未启用 Device Flow，请在 GitHub 设置中开启',
      );
    }
    if (error == 'incorrect_client_credentials' ||
        error == 'unauthorized_client' ||
        status == 404) {
      return const GithubException(
        GithubErrorKind.badRequest,
        'client_id 无效或应用不存在，请检查 OAuth App 配置',
      );
    }
    if (error == 'access_denied') {
      return const GithubException(GithubErrorKind.denied, '你已取消授权');
    }
    if (error == 'expired_token') {
      return const GithubException(
        GithubErrorKind.expired,
        '授权码已过期，请重新获取',
      );
    }
    if (status >= 500) {
      return GithubException(
        GithubErrorKind.network,
        'GitHub 服务暂时不可用，请稍后重试',
        statusCode: status,
      );
    }
    return GithubException(
      GithubErrorKind.unknown,
      description ?? error ?? 'GitHub 返回错误（HTTP $status）',
      statusCode: status,
    );
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    super.dispose();
  }
}
