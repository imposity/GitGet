/// GitHub OAuth App settings for the Device Flow login (方案 A).
///
/// The client id is public and safe to ship; Device Flow does not use a
/// client secret. Provide it either by editing [clientId] below or at build
/// time with `--dart-define=GITHUB_CLIENT_ID=Ov23li...`.
class GithubOAuthConfig {
  const GithubOAuthConfig._();

  static const String clientId = String.fromEnvironment(
    'GITHUB_CLIENT_ID',
    defaultValue: 'Ov23liAKbx7l6ydFb9nm',
  );

  /// `public_repo` allows starring / unstarring public repositories;
  /// `read:user` lets us read the signed-in profile.
  static const String scope = 'public_repo read:user';

  static const String deviceCodeUrl = 'https://github.com/login/device/code';
  static const String tokenUrl = 'https://github.com/login/oauth/access_token';
  static const String verificationUrl = 'https://github.com/login/device';
  static const String apiBase = 'https://api.github.com';
}
