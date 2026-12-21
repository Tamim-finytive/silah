import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:masjid_namaz_app/core/constants/app_colors.dart';
import 'package:masjid_namaz_app/core/constants/app_spacing.dart';
import 'package:masjid_namaz_app/core/l10n/language_provider.dart';
import 'package:masjid_namaz_app/core/network/api_service.dart';
import 'package:masjid_namaz_app/core/services/notification_service.dart';
import 'package:masjid_namaz_app/core/services/sms_otp_service.dart';
import 'package:masjid_namaz_app/features/admin/presentation/screens/admin_dashboard_screen.dart';
import 'package:masjid_namaz_app/features/admin/presentation/screens/super_admin_dashboard_screen.dart';
import 'package:masjid_namaz_app/features/auth/presentation/screens/onboarding_screen.dart';
import 'package:masjid_namaz_app/features/prayer_times/presentation/screens/home_screen.dart';

class OtpVerificationScreen extends ConsumerStatefulWidget {
  final String phone;
  final int initialValiditySeconds;
  final DateTime? expiresAt;

  const OtpVerificationScreen({
    super.key,
    required this.phone,
    this.initialValiditySeconds = 300,
    this.expiresAt,
  });

  @override
  ConsumerState<OtpVerificationScreen> createState() =>
      _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends ConsumerState<OtpVerificationScreen> {
  static const int _otpLength = 6;
  static const int _resendCooldownSeconds = 30;

  late final List<TextEditingController> _controllers;
  late final List<FocusNode> _focusNodes;

  StreamSubscription<String>? _smsSubscription;
  Timer? _countdownTimer;

  late DateTime _otpExpiresAt;
  late DateTime _resendAvailableAt;
  int _remainingSeconds = 300;
  int _resendRemainingSeconds = _resendCooldownSeconds;

  bool _isVerifying = false;
  bool _isResending = false;
  bool _autoFilledFromSms = false;
  String? _errorMessage;
  String? _lastAutoAttemptedOtp;

  @override
  void initState() {
    super.initState();
    _controllers = List.generate(_otpLength, (_) => TextEditingController());
    _focusNodes = List.generate(
      _otpLength,
      (index) => FocusNode(
        onKeyEvent: (node, event) => _handleKeyEvent(index, event),
      ),
    );

    final now = DateTime.now();
    _otpExpiresAt = widget.expiresAt ??
        now.add(Duration(seconds: widget.initialValiditySeconds));
    _resendAvailableAt =
        now.add(const Duration(seconds: _resendCooldownSeconds));
    _syncTimers();

    _countdownTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _syncTimers(),
    );

    _smsSubscription = SmsOtpService.instance.otpStream.listen(_onSmsOtpArrived);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final pendingOtp = SmsOtpService.instance.consumePendingOtp();
      if (pendingOtp != null) {
        _onSmsOtpArrived(pendingOtp);
      } else if (mounted) {
        _focusNodes.first.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _smsSubscription?.cancel();
    SmsOtpService.instance.stopListening();
    for (final controller in _controllers) {
      controller.dispose();
    }
    for (final node in _focusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  void _syncTimers() {
    final now = DateTime.now();
    final validityLeft =
        _otpExpiresAt.difference(now).inSeconds.clamp(0, 86400);
    final resendLeft =
        _resendAvailableAt.difference(now).inSeconds.clamp(0, 86400);
    if (!mounted) return;
    if (validityLeft != _remainingSeconds ||
        resendLeft != _resendRemainingSeconds) {
      setState(() {
        _remainingSeconds = validityLeft;
        _resendRemainingSeconds = resendLeft;
      });
    }
  }

  KeyEventResult _handleKeyEvent(int index, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.backspace &&
        _controllers[index].text.isEmpty &&
        index > 0) {
      _controllers[index - 1].clear();
      _focusNodes[index - 1].requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  String get _currentOtp => _controllers.map((c) => c.text).join();

  bool get _isExpired => _remainingSeconds <= 0;

  String _formatDuration(int totalSeconds) {
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  String get _displayPhone {
    final trimmed = widget.phone.trim();
    if (trimmed.startsWith('+')) return trimmed;
    if (trimmed.length == 10) return '+91 $trimmed';
    return trimmed;
  }

  void _applyOtpDigits(String digits, {int startIndex = 0}) {
    if (digits.length >= _otpLength) {
      final code = digits.substring(0, _otpLength);
      for (var i = 0; i < _otpLength; i++) {
        _controllers[i].value = TextEditingValue(
          text: code[i],
          selection: const TextSelection.collapsed(offset: 1),
        );
      }
      _focusNodes.last.unfocus();
      return;
    }

    var cursor = startIndex;
    for (var i = 0; i < digits.length && cursor < _otpLength; i++) {
      _controllers[cursor].value = TextEditingValue(
        text: digits[i],
        selection: const TextSelection.collapsed(offset: 1),
      );
      cursor++;
    }
    if (cursor < _otpLength) {
      _focusNodes[cursor].requestFocus();
    } else {
      _focusNodes.last.unfocus();
    }
  }

  void _onDigitChanged(int index, String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) {
      if (_controllers[index].text.isNotEmpty) {
        _controllers[index].clear();
      }
      if (_errorMessage != null) {
        setState(() => _errorMessage = null);
      }
      return;
    }

    if (digits.length > 1) {
      _applyOtpDigits(digits, startIndex: digits.length >= _otpLength ? 0 : index);
    } else {
      _controllers[index].value = TextEditingValue(
        text: digits,
        selection: const TextSelection.collapsed(offset: 1),
      );
      if (index < _otpLength - 1) {
        _focusNodes[index + 1].requestFocus();
      } else {
        _focusNodes[index].unfocus();
      }
    }

    if (_errorMessage != null || _autoFilledFromSms) {
      setState(() {
        _errorMessage = null;
        _autoFilledFromSms = false;
      });
    }

    final fullOtp = _currentOtp;
    if (fullOtp.length == _otpLength && !_isVerifying && !_isExpired) {
      _verifyOtp(otpOverride: fullOtp);
    }
  }

  void _onSmsOtpArrived(String otp) {
    if (!mounted || _isVerifying || _isExpired) return;
    if (_lastAutoAttemptedOtp == otp) return;
    _lastAutoAttemptedOtp = otp;

    _applyOtpDigits(otp);
    setState(() {
      _autoFilledFromSms = true;
      _errorMessage = null;
    });

    _verifyOtp(otpOverride: otp);
  }

  Future<void> _verifyOtp({String? otpOverride}) async {
    if (_isVerifying) return;
    final lang = ref.read(languageProvider.notifier);

    if (_isExpired) {
      setState(() {
        _errorMessage = lang.tr(
          en: 'OTP has expired. Please request a new OTP.',
          ta: 'OTP காலாவதியாகிவிட்டது. புதிய OTP ஐக் கோரவும்.',
        );
      });
      return;
    }

    final otp = (otpOverride ?? _currentOtp).trim();
    if (!RegExp(r'^\d{6}$').hasMatch(otp)) {
      setState(() {
        _errorMessage = lang.tr(
          en: 'Please enter the 6-digit OTP',
          ta: '6 இலக்க OTP ஐ உள்ளிடவும்',
        );
      });
      return;
    }

    setState(() {
      _isVerifying = true;
      _errorMessage = null;
    });

    try {
      final result = await ApiService.instance.verifyOtp(widget.phone, otp);
      if (ApiService.instance.currentUser == null) {
        throw StateError('OTP verification failed. Please try again.');
      }

      await SmsOtpService.instance.stopListening();
      final user = await ApiService.instance.getProfile() ??
          ApiService.instance.currentUser;
      if (!mounted) return;

      NotificationService.instance.configureAfterLogin();
      setState(() => _isVerifying = false);

      final isSuperAdmin = user?['isSuperAdmin'] == true;
      final adminRoles = user?['adminRoles'] as List<dynamic>?;
      final isOnboarded = user?['isOnboarded'] == true ||
          (user?['name'] != null &&
              user!['name'].toString().trim().isNotEmpty &&
              user['name'].toString().trim() != 'User');
      final isNewUser = result['isNewUser'] == true;

      if (isSuperAdmin) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(
              builder: (_) => const SuperAdminDashboardScreen()),
          (_) => false,
        );
      } else if (adminRoles != null && adminRoles.isNotEmpty) {
        final firstAdminRole =
            adminRoles.first is Map ? adminRoles.first as Map : null;
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(
            builder: (_) => AdminDashboardScreen(
              masjidId: firstAdminRole?['masjidId']?.toString(),
              masjidName: firstAdminRole?['masjidName']?.toString(),
            ),
          ),
          (_) => false,
        );
      } else if (isNewUser || !isOnboarded) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(
            builder: (_) => OnboardingScreen(phone: widget.phone),
          ),
          (_) => false,
        );
      } else {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const HomeScreen()),
          (_) => false,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isVerifying = false;
        _autoFilledFromSms = false;
        _errorMessage = ApiService.getErrorMessage(
          e,
          fallback: 'OTP is invalid',
        );
      });
    }
  }

  Future<void> _resendOtp() async {
    if (_isResending || _isVerifying || _resendRemainingSeconds > 0) return;

    setState(() {
      _isResending = true;
      _errorMessage = null;
      _autoFilledFromSms = false;
      _lastAutoAttemptedOtp = null;
    });

    try {
      await SmsOtpService.instance.startListening(requestPermission: false);
      final response = await ApiService.instance.sendOtp(widget.phone);
      if (!mounted) return;

      final expiresInSeconds =
          (response['expiresInSeconds'] as num?)?.toInt() ?? 300;
      final parsedExpiry = response['expiresAt'] is String
          ? DateTime.tryParse(response['expiresAt'] as String)?.toLocal()
          : null;
      final now = DateTime.now();

      for (final controller in _controllers) {
        controller.clear();
      }

      setState(() {
        _isResending = false;
        _otpExpiresAt =
            parsedExpiry ?? now.add(Duration(seconds: expiresInSeconds));
        _resendAvailableAt =
            now.add(const Duration(seconds: _resendCooldownSeconds));
      });
      _syncTimers();
      _focusNodes.first.requestFocus();

      final pendingOtp = SmsOtpService.instance.consumePendingOtp();
      if (pendingOtp != null) {
        _onSmsOtpArrived(pendingOtp);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isResending = false;
        _errorMessage = ApiService.getErrorMessage(
          e,
          fallback: 'Could not resend OTP. Please try again.',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(languageProvider);
    final lang = ref.read(languageProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: Text(lang.tr(en: 'Verify OTP', ta: 'OTP சரிபார்ப்பு')),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              padding: AppSpacing.screenPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 16),
                  Center(
                    child: Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: const Icon(
                        Icons.sms_outlined,
                        size: 34,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    lang.tr(
                      en: 'Enter 6-digit OTP',
                      ta: '6 இலக்க OTP ஐ உள்ளிடவும்',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 4,
                    children: [
                      Text(
                        lang.tr(
                          en: 'Sent via SMS to',
                          ta: 'SMS மூலம் அனுப்பப்பட்ட எண்',
                        ),
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          _displayPhone,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: (_isVerifying || _isResending)
                            ? null
                            : () => Navigator.pop(context),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          lang.tr(en: 'Change', ta: 'மாற்று'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // 5-minute OTP validity timer badge
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: (_isExpired
                                ? AppColors.emergency
                                : AppColors.primary)
                            .withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: (_isExpired
                                  ? AppColors.emergency
                                  : AppColors.primary)
                              .withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _isExpired
                                ? Icons.timer_off_outlined
                                : Icons.timer_outlined,
                            size: 18,
                            color: _isExpired
                                ? AppColors.emergency
                                : AppColors.primary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _isExpired
                                ? lang.tr(
                                    en: 'OTP expired',
                                    ta: 'OTP காலாவதியாகிவிட்டது',
                                  )
                                : '${lang.tr(en: 'OTP valid for', ta: 'OTP செல்லுபடியாகும் நேரம்')} ${_formatDuration(_remainingSeconds)}',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: _isExpired
                                  ? AppColors.emergency
                                  : AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // 6-digit OTP boxes (always LTR)
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: AutofillGroup(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: List.generate(_otpLength, (index) {
                          return SizedBox(
                            width: 46,
                            child: TextField(
                              controller: _controllers[index],
                              focusNode: _focusNodes[index],
                              enabled: !_isVerifying && !_isResending,
                              keyboardType: TextInputType.number,
                              textAlign: TextAlign.center,
                              maxLength: _otpLength,
                              autofillHints: index == 0
                                  ? const [AutofillHints.oneTimeCode]
                                  : null,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                              ),
                              decoration: InputDecoration(
                                counterText: '',
                                contentPadding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                filled: true,
                                fillColor: AppColors.surfaceCard,
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(
                                    color: _errorMessage != null
                                        ? AppColors.emergency
                                        : AppColors.outline,
                                  ),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(
                                    color: _errorMessage != null
                                        ? AppColors.emergency
                                        : AppColors.primary,
                                    width: 2,
                                  ),
                                ),
                              ),
                              onChanged: (value) =>
                                  _onDigitChanged(index, value),
                            ),
                          );
                        }),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  if (_autoFilledFromSms && _errorMessage == null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.check_circle_outline,
                            size: 16,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            lang.tr(
                              en: 'OTP detected from SMS, verifying...',
                              ta: 'SMS இல் இருந்து OTP பெறப்பட்டது, சரிபார்க்கிறது...',
                            ),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),

                  if (_errorMessage != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Text(
                        _errorMessage!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.emergency,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),

                  const SizedBox(height: 8),
                  ElevatedButton(
                    onPressed: (_isVerifying || _isResending || _isExpired)
                        ? null
                        : () => _verifyOtp(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: _isVerifying
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : Text(
                            lang.tr(
                              en: 'Verify & Continue',
                              ta: 'சரிபார்த்து தொடர்க',
                            ),
                          ),
                  ),
                  const SizedBox(height: 14),
                  Center(
                    child: TextButton.icon(
                      onPressed: (_isVerifying ||
                              _isResending ||
                              _resendRemainingSeconds > 0)
                          ? null
                          : _resendOtp,
                      icon: _isResending
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh, size: 18),
                      label: Text(
                        _resendRemainingSeconds > 0
                            ? '${lang.tr(en: 'Resend OTP in', ta: 'மீண்டும் OTP அனுப்ப')} ${_formatDuration(_resendRemainingSeconds)}'
                            : lang.tr(
                                en: 'Resend OTP',
                                ta: 'மீண்டும் OTP அனுப்பு',
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
