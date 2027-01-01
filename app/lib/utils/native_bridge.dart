import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Thin bridge to the Android/iOS host for capabilities that don't need an
/// extra pub dependency: saving/sharing poster images and daily reminders.
class NativeBridge {
  static const MethodChannel _channel = MethodChannel('gitget/native');

  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static Future<bool> saveImageToGallery(
    Uint8List bytes,
    String fileName,
  ) async {
    if (!isSupported) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'saveImageToGallery',
        {'bytes': bytes, 'fileName': fileName},
      );
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> shareImage(
    Uint8List bytes,
    String fileName, {
    String? text,
  }) async {
    if (!isSupported) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'shareImage',
        {'bytes': bytes, 'fileName': fileName, 'text': text},
      );
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Enables/disables a daily local notification at [hour]:[minute].
  static Future<bool> setDailyReminder({
    required bool enabled,
    int hour = 9,
    int minute = 0,
  }) async {
    if (!isSupported) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'setDailyReminder',
        {'enabled': enabled, 'hour': hour, 'minute': minute},
      );
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Stores a secret encrypted with a key held in the platform keystore.
  static Future<bool> saveSecret(String key, String value) async {
    if (!isSupported) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'saveSecret',
        {'key': key, 'value': value},
      );
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Reads a secret stored by [saveSecret]; null when missing or unreadable.
  static Future<String?> readSecret(String key) async {
    if (!isSupported) return null;
    try {
      return await _channel.invokeMethod<String>('readSecret', {'key': key});
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static Future<bool> deleteSecret(String key) async {
    if (!isSupported) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('deleteSecret', {
        'key': key,
      });
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
