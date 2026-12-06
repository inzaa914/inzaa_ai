import 'package:flutter/services.dart';

class PlatformBridge {
  static const _channel = MethodChannel('com.inzaa.ai/platform');

  Future<String> saveVideoToGallery({
    required String localPath,
    required String displayName,
  }) async {
    final uri = await _channel.invokeMethod<String>('saveVideoToGallery', {
      'path': localPath,
      'displayName': displayName,
    });
    if (uri == null || uri.isEmpty) {
      throw StateError('Gallery export returned an empty MediaStore URI.');
    }
    return uri;
  }

  Future<void> showCompletionNotification({
    required String title,
    required String body,
  }) async {
    try {
      await _channel.invokeMethod<bool>('showCompletionNotification', {
        'title': title,
        'body': body,
      });
    } on MissingPluginException {
      // Non-fatal.
    }
  }

  Future<void> setWakeLock(bool enabled) async {
    try {
      await _channel.invokeMethod<bool>('setWakeLock', {'enabled': enabled});
    } on MissingPluginException {
      // Non-fatal.
    }
  }
}
