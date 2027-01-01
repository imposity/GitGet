import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gitget/services/github_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('requestDeviceCode parses the device flow response', () async {
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.toString(), 'https://github.com/login/device/code');
      expect(request.bodyFields['client_id'], 'cid');
      expect(request.bodyFields['scope'], contains('public_repo'));
      return http.Response(
        jsonEncode({
          'device_code': 'dev-123',
          'user_code': 'ABCD-1234',
          'verification_uri': 'https://github.com/login/device',
          'expires_in': 900,
          'interval': 5,
        }),
        200,
      );
    });
    final service = GithubService(
      client: client,
      secretStore: InMemorySecretStore(),
      clientId: 'cid',
    );
    await service.init();
    final code = await service.requestDeviceCode();
    expect(code.deviceCode, 'dev-123');
    expect(code.userCode, 'ABCD-1234');
    expect(code.interval, 5);
    expect(code.verificationUri, 'https://github.com/login/device');
  });

  test('requestDeviceCode reports a missing client id', () async {
    final service = GithubService(
      client: MockClient((_) async => http.Response('', 500)),
      secretStore: InMemorySecretStore(),
      clientId: '',
    );
    await service.init();
    expect(service.isConfigured, isFalse);
    await expectLater(
      service.requestDeviceCode(),
      throwsA(
        isA<GithubException>().having(
          (e) => e.kind,
          'kind',
          GithubErrorKind.notConfigured,
        ),
      ),
    );
  });

  test('polls device flow, stores the token and mirrors stars', () async {
    var tokenPolls = 0;
    final requests = <String>[];
    final client = MockClient((request) async {
      final url = request.url.toString();
      requests.add('${request.method} $url');
      if (url == 'https://github.com/login/device/code') {
        return http.Response(
          jsonEncode({
            'device_code': 'dev-123',
            'user_code': 'ABCD-1234',
            'verification_uri': 'https://github.com/login/device',
            'expires_in': 900,
            'interval': 0,
          }),
          200,
        );
      }
      if (url == 'https://github.com/login/oauth/access_token') {
        tokenPolls++;
        if (tokenPolls == 1) {
          return http.Response(
            jsonEncode({'error': 'authorization_pending'}),
            200,
          );
        }
        expect(request.bodyFields['grant_type'],
            'urn:ietf:params:oauth:grant-type:device_code');
        expect(request.bodyFields.containsKey('client_secret'), isFalse);
        return http.Response(jsonEncode({'access_token': 'tok'}), 200);
      }
      if (url == 'https://api.github.com/user') {
        expect(request.headers['authorization'], 'Bearer tok');
        return http.Response(
          jsonEncode({
            'login': 'octocat',
            'name': 'The Octocat',
            'avatar_url': 'https://avatars.githubusercontent.com/u/1',
          }),
          200,
        );
      }
      if (url == 'https://api.github.com/user/starred/owner/repo') {
        expect(request.headers['authorization'], 'Bearer tok');
        if (request.method == 'PUT') return http.Response('', 204);
        if (request.method == 'DELETE') return http.Response('', 204);
      }
      return http.Response('', 404);
    });
    final store = InMemorySecretStore();
    final service = GithubService(
      client: client,
      secretStore: store,
      clientId: 'cid',
    );
    await service.init();
    final code = await service.requestDeviceCode();
    final user = await service.pollForToken(code);
    expect(user?.login, 'octocat');
    expect(service.isConnected, isTrue);
    expect(await store.read('github_access_token'), 'tok');

    await service.syncBookmark('owner/repo', true);
    await _waitUntil(() => service.pendingCount == 0);
    await service.syncBookmark('owner/repo', false);
    await _waitUntil(() => service.pendingCount == 0);

    expect(
      requests.where((r) => r.contains('/user/starred/owner/repo')).toList(),
      [
        'PUT https://api.github.com/user/starred/owner/repo',
        'DELETE https://api.github.com/user/starred/owner/repo',
      ],
    );
    service.dispose();
  });

  test('401 clears the session and keeps pending stars for re-login',
      () async {
    final store = InMemorySecretStore();
    await store.write('github_access_token', 'expired');
    final client = MockClient((request) async {
      if (request.url.path == '/user/starred/owner/repo') {
        return http.Response(jsonEncode({'message': 'Bad credentials'}), 401);
      }
      return http.Response('', 404);
    });
    final service = GithubService(
      client: client,
      secretStore: store,
      clientId: 'cid',
    );
    await service.init();
    await service.syncBookmark('owner/repo', true);
    await _waitUntil(() => !service.isConnected);
    expect(service.authExpired, isTrue);
    expect(service.pendingCount, 1);
    expect(await store.read('github_access_token'), isNull);
    service.dispose();
  });

  test('network failure keeps the op queued with an error message', () async {
    final store = InMemorySecretStore();
    await store.write('github_access_token', 'tok');
    final client = MockClient((request) async {
      throw http.ClientException('offline');
    });
    final service = GithubService(
      client: client,
      secretStore: store,
      clientId: 'cid',
    );
    await service.init();
    await service.syncBookmark('owner/repo', true);
    await _waitUntil(() => service.lastError != null);
    expect(service.pendingCount, 1);
    expect(service.isConnected, isTrue);
    expect(service.lastError, contains('网络'));
    service.dispose();
  });
}

Future<void> _waitUntil(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 3),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('condition not met within $timeout');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}
