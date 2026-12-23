import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

abstract final class PlatformBridge {
  static const _channel = MethodChannel('tv.djoutik/platform');
  static void Function(bool active)? onPictureInPicture;
  static bool supportsPictureInPicture = false;
  static bool isTv = false;

  static Future<void> initialize() async {
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'pictureInPicture') {
        onPictureInPicture?.call(call.arguments as bool);
      }
    });
    try {
      isTv = await _channel.invokeMethod<bool>('isTelevision') ?? false;
      supportsPictureInPicture =
          !isTv &&
          (await _channel.invokeMethod<bool>('supportsPictureInPicture') ??
              false);
    } on MissingPluginException {
      supportsPictureInPicture = false;
    }
  }

  static bool get supportsFullScreen => Platform.isMacOS;

  static void toggleFullScreen() =>
      unawaited(_channel.invokeMethod<bool>('toggleFullScreen'));

  static Future<bool> leaveFullScreen() async =>
      supportsFullScreen &&
      (await _channel.invokeMethod<bool>('leaveFullScreen') ?? false);

  static Future<void> setPlaying(bool playing) async {
    if (!supportsPictureInPicture) return;
    await _channel.invokeMethod<void>('setPlaying', playing);
  }

  static void enterPictureInPicture() =>
      unawaited(_channel.invokeMethod<void>('enterPictureInPicture'));
}
