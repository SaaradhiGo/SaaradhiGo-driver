import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/widgets/buttons.dart';
import 'providers/auth_notifier.dart';
import 'providers/auth_state.dart';
import 'package:saaradhigo_driver/ui/sg_l10n.dart';
import 'package:saaradhigo_driver/ui/sg_text.dart';

class OtpVerificationScreen extends ConsumerStatefulWidget {
  final String phoneNumber;

  /// Reached from "Want to drive? Sign up": the code is verified first and the
  /// account is created (or signed in) with the proof.
  final bool signUp;

  const OtpVerificationScreen({
    super.key,
    required this.phoneNumber,
    this.signUp = false,
  });

  @override
  ConsumerState<OtpVerificationScreen> createState() =>
      _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends ConsumerState<OtpVerificationScreen> {
  final _otpController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  final _continueKey = GlobalKey();

  /// The inset the form was last brought into view for. The keyboard opens
  /// over many frames, so every change of inset scrolls again; the last one,
  /// at the settled inset, wins (same rule as the sign-in screen).
  double _handledInset = 0;

  void _keepButtonVisible() {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    if (inset <= 0) {
      _handledInset = 0;
      return;
    }
    if (inset == _handledInset) return;
    _handledInset = inset;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _continueKey.currentContext;
      if (!mounted || target == null) return;
      Scrollable.ensureVisible(
        target,
        alignment: 1.0,
        duration: const Duration(milliseconds: 100),
      );
    });
  }

  Timer? _timer;
  int _countdown = 60;
  bool _canResend = false;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    setState(() {
      _countdown = 60;
      _canResend = false;
    });
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_countdown > 0) {
        setState(() => _countdown--);
      } else {
        setState(() => _canResend = true);
        timer.cancel();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otpController.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState?.validate() ?? false) {
      ref
          .read(authNotifierProvider.notifier)
          .verifyOtp(
            widget.phoneNumber,
            _otpController.text.trim(),
            signUp: widget.signUp,
          );
    }
  }

  /// Signed in with a number that has no driver account: nothing was created.
  /// Ask, and finish sign-up with the server's proof (no second code).
  Future<void> _askToSignUp() async {
    final l = sgL10n(context);
    final notifier = ref.read(authNotifierProvider.notifier);
    final yes = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialog) => AlertDialog(
        key: const Key('no_driver_account_dialog'),
        content: Text(l.loginNoDriverAccount),
        actions: [
          TextButton(
            key: const Key('no_driver_account_cancel'),
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(l.cmCancel),
          ),
          TextButton(
            key: const Key('no_driver_account_sign_up'),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(l.loginSignUpHeading),
          ),
        ],
      ),
    );
    if (yes == true) {
      await notifier.confirmSignUp();
    } else {
      notifier.declineSignUp();
    }
  }

  void _resend() {
    if (_canResend) {
      ref
          .read(authNotifierProvider.notifier)
          .requestOtp(widget.phoneNumber, signUp: widget.signUp);
      _startTimer();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = sgL10n(context);
    final authState = ref.watch(authNotifierProvider);
    final isLoading =
        authState is AuthVerifyingOtp || authState is AuthRequestingOtp;

    ref.listen<AuthState>(authNotifierProvider, (previous, next) {
      if (next is AuthAccountNotFound) {
        _askToSignUp();
      }
      if (next is AuthError) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(next.message),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    });

    _keepButtonVisible();
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final gap = keyboardOpen ? AppSpacing.sm : AppSpacing.lg;
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: SingleChildScrollView(
          // With the keyboard up there is room for the heading, the box and
          // the button only: tight spacing keeps all of it in view.
          padding: EdgeInsets.symmetric(
            horizontal: AppSpacing.margin,
            vertical: keyboardOpen ? AppSpacing.sm : AppSpacing.margin,
          ),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l.otpHeadline,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  l.otpSentTo(maskedPhone(widget.phoneNumber)),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
                SizedBox(height: gap),
                TextFormField(
                  controller: _otpController,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  textAlign: TextAlign.center,
                  autofocus: true,
                  style: AppTypography.dataMono.copyWith(
                    fontSize: SgText.sizeHeading,
                  ),
                  decoration: const InputDecoration(counterText: ''),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return l.otpEnterCode;
                    }
                    if (value.length != 6 ||
                        !RegExp(r'^\d+$').hasMatch(value)) {
                      return l.otpSixDigits;
                    }
                    return null;
                  },
                ),
                SizedBox(height: gap),
                PrimaryButton(
                  key: _continueKey,
                  text: l.otpContinue,
                  isLoading: isLoading,
                  onPressed: isLoading ? () {} : _submit,
                ),
                const SizedBox(height: AppSpacing.md),
                TextButton(
                  onPressed: _canResend && !isLoading ? _resend : null,
                  child: Text(
                    _canResend ? l.otpResend : l.otpResendIn(_countdown),
                    style: AppTypography.bodyMd.copyWith(
                      fontWeight: FontWeight.w600,
                      color: _canResend
                          ? AppColors.onBackground
                          : AppColors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "+91 ••••• •5176": enough to recognise the number, not to read it out.
String maskedPhone(String phone) {
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  if (digits.length < 4) return phone;
  final last = digits.substring(digits.length - 4);
  final prefix = phone.startsWith('+') && digits.length > 10
      ? '+${digits.substring(0, digits.length - 10)} '
      : '';
  return '$prefix••••• •$last';
}
