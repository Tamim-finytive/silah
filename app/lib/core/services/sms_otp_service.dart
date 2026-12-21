import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class SmsOtpService {
  static final SmsOtpService instance = SmsOtpService._internal();
  static const MethodChannel _channel = MethodChannel('silah/sms');

  final StreamController<String> _otpController =
      StreamController<String>.broadcast();
  String? _pendingOtp;
  DateTime? _pendingOtpAt;

  SmsOtpService._internal() {
    _channel.setMethodCallHandler(_handleMethodCall);
  }

  Stream<String> get otpStream => _otpController.stream;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<dynamic> _handleMethodCall(MethodCall call) async {
    if (call.method == 'onOtpReceived') {
      final args = call.arguments;
      final rawOtp =
          args is Map ? args['otp']?.toString().trim() : args?.toString().trim();
      if (rawOtp != null && RegExp(r'^\d{6}$').hasMatch(rawOtp)) {
        _pendingOtp = rawOtp;
        _pendingOtpAt = DateTime.now();
        _otpController.add(rawOtp);
      }
    }
    return null;
  }

  String? consumePendingOtp() {
    final otp = _pendingOtp;
    final receivedAt = _pendingOtpAt;
    _pendingOtp = null;
    _pendingOtpAt = null;
    if (otp == null || receivedAt == null) return null;
    if (DateTime.now().difference(receivedAt).inMinutes >= 5) {
      return null;
    }
    return otp;
  }

  Future<bool> startListening({bool requestPermission = true}) async {
    if (!_isAndroid) return false;
    try {
      final granted = await _channel.invokeMethod<bool>(
        'startSmsListener',
        {'requestPermission': requestPermission},
      );
      return granted == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> stopListening() async {
    _pendingOtp = null;
    _pendingOtpAt = null;
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('stopSmsListener');
    } catch (_) {}
  }
}
