import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class AppUpdateService {
  AppUpdateService._();

  static final AppUpdateService instance = AppUpdateService._();
  static const MethodChannel _channel = MethodChannel('silah/in_app_update');

  /// Checks Google Play for an available update and starts the native
  /// immediate (force) update flow when allowed.
  ///
  /// Fails silently when running outside Android, in sideloaded/debug builds,
  /// or when Google Play Services is unavailable.
  Future<String> checkForImmediateUpdate() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return 'unsupported';
    }
    try {
      final result = await _channel
          .invokeMapMethod<String, dynamic>('checkForImmediateUpdate');
      return result?['status']?.toString() ?? 'unavailable';
    } catch (e) {
      if (kDebugMode) {
        debugPrint('AppUpdateService.checkForImmediateUpdate failed: $e');
      }
      return 'unavailable';
    }
  }
}
