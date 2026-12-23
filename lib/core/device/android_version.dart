import 'package:flutter/services.dart';

const _channel = MethodChannel('saaradhigo/device');

/// The Android SDK level (33 = Android 13), or null when unknown (iOS, tests).
Future<int?> readAndroidSdkInt() async {
  try {
    return await _channel.invokeMethod<int>('sdkInt');
  } on Object {
    return null;
  }
}

/// Android 13 and later show their own "Copied to clipboard" confirmation, so
/// the app's banner would say it twice. Older Android (and anything unknown)
/// shows nothing by itself, so the app says it.
bool appShouldConfirmCopy(int? sdkInt) => sdkInt == null || sdkInt < 33;
