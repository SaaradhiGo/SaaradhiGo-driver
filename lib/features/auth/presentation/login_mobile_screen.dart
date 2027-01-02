import '../../about/about_screen.dart'
    show PolicyLink, kDriverPolicyLinks, openPolicy;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show FilteringTextInputFormatter, LengthLimitingTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../ui/sg_text.dart';
import '../../../ui/sg_layout.dart';
import '../../../ui/sg_tokens.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../core/market/device_country.dart';
import '../../../core/market/market_config.dart';
import '../../../core/market/market_providers.dart';
import '../../../core/theme/locale_controller.dart';
import 'providers/auth_notifier.dart';
import 'providers/auth_state.dart';

import 'package:saaradhigo_driver/ui/sg_brand.dart';

import '../../../ui/sg_l10n.dart';
import '../../../ui/sg_banner.dart';

/// The login screen: one mobile-number field, with email + password a tap away.
///
/// Both ways land on the same session, because the server returns the same
/// envelope for both (asserted in test/auth_contract_conformance_test.dart
/// against its captured output). The country prefix lives inside the number
/// field and opens a sheet; the language is a globe at the top-right.
class LoginMobileScreen extends ConsumerStatefulWidget {
  const LoginMobileScreen({super.key});

  @override
  ConsumerState<LoginMobileScreen> createState() => _LoginMobileScreenState();
}

class _LoginMobileScreenState extends ConsumerState<LoginMobileScreen> {
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _phoneFormKey = GlobalKey<FormState>();
  final _emailFormKey = GlobalKey<FormState>();
  final _sendKey = GlobalKey();

  bool _emailMode = false;

  /// Sign-up mode: the same number flow with its own heading. The server
  /// creates the account on the first verified code (the request already
  /// names role=driver), and a number that already exists simply signs in.
  bool _signUp = false;
  bool _obscurePassword = true;

  /// The inset and mode the form was last brought into view for. The keyboard
  /// opens over many frames, so every change of inset (and every mode switch
  /// while it is open) scrolls again; the last one, at the settled inset, wins.
  double _handledInset = 0;
  bool _handledEmailMode = false;

  /// With the keyboard open, scroll the form so its button (and so the field
  /// above it) sits just above the keyboard.
  void _keepButtonVisible() {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    if (inset <= 0) {
      _handledInset = 0;
      _handledEmailMode = _emailMode;
      return;
    }
    if (inset == _handledInset && _emailMode == _handledEmailMode) return;
    _handledInset = inset;
    _handledEmailMode = _emailMode;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _sendKey.currentContext;
      if (!mounted || target == null) return;
      Scrollable.ensureVisible(
        target,
        alignment: 1.0,
        duration: const Duration(milliseconds: 100),
      );
    });
  }

  @override
  void initState() {
    super.initState();
    _startOnDeviceCountry();
  }

  /// A fresh install (no cached or chosen market) starts on the SIM / network
  /// / locale country. A returning driver keeps the market they already had.
  Future<void> _startOnDeviceCountry() async {
    final store = ref.read(marketConfigStoreProvider);
    if (store.countryChosen) return;
    final country = await ref.read(deviceCountryProvider.future);
    if (!mounted || store.countryChosen) return;
    await store.selectCountry(country.code);
  }

  String _countryName(SignInCountry c) => switch (c) {
    SignInCountry.india => sgL10n(context).loginCountryIndia,
    SignInCountry.usa => sgL10n(context).loginCountryUnitedStates,
  };

  @override
  void dispose() {
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submitPhone() {
    if (_phoneFormKey.currentState?.validate() ?? false) {
      // India still builds +91XXXXXXXXXX exactly as before; another market uses
      // its own dialling code from app-config.
      final phone =
          '${ref.read(marketConfigProvider).dialPrefix}${_phoneController.text.trim()}';
      ref
          .read(authNotifierProvider.notifier)
          .requestOtp(phone, signUp: _signUp);
    }
  }

  void _submitEmail() {
    if (_emailFormKey.currentState?.validate() ?? false) {
      ref
          .read(authNotifierProvider.notifier)
          .emailLogin(
            email: _emailController.text,
            password: _passwordController.text,
          );
    }
  }

  Future<void> _forgotPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      _show(sgL10n(context).loginEnterEmailFirst);
      return;
    }

    try {
      final message = await ref
          .read(authNotifierProvider.notifier)
          .requestPasswordReset(email);
      if (mounted) _show(message);
    } catch (e) {
      // The server answers the same way for a known and an unknown address;
      // only a transport failure reaches here.
      if (mounted) {
        _show(sgL10n(context).loginServerUnreachable);
      }
    }
  }

  void _show(String message, {bool isError = false}) {
    if (!mounted) return;
    showSgBanner(context, message, error: true);
  }

  /// A sheet closing hands focus back to the field it came from; choosing a
  /// country or language must not pop the keyboard.
  void _dropFocus() {
    FocusManager.instance.primaryFocus?.unfocus();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => FocusManager.instance.primaryFocus?.unfocus(),
    );
  }

  Future<void> _openCountrySheet() async {
    final selected = SignInCountry.fromIso(
      ref.read(marketConfigProvider).countryCode,
    );
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showModalBottomSheet<SignInCountry>(
      context: context,
      builder: (sheet) => _ChoiceSheet<SignInCountry>(
        title: sgL10n(sheet).loginCountryLabel,
        selected: selected,
        options: [
          for (final c in SignInCountry.values)
            _Choice(
              value: c,
              key: Key('country_option_${c.code}'),
              label: '${c.flag}  ${_countryName(c)} (${c.dialPrefix})',
            ),
        ],
      ),
    );
    _dropFocus();
    if (picked == null || !mounted) return;
    await ref.read(marketConfigStoreProvider).selectCountry(picked.code);
  }

  /// Each language in its own script, whatever the app language is.
  static String _languageName(String code) => switch (code) {
    'te' => 'తెలుగు',
    'hi' => 'हिन्दी',
    'es' => 'Español',
    _ => 'English',
  };

  Future<void> _openLanguageSheet() async {
    final current = ref.read(localeControllerProvider).languageCode;
    FocusManager.instance.primaryFocus?.unfocus();
    final country = ref.read(marketConfigProvider).countryCode;
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => _ChoiceSheet<String>(
        title: sgL10n(sheet).languageTitle,
        selected: current,
        options: [
          for (final code in languagesForCountry(country))
            _Choice(
              value: code,
              key: Key('language_option_$code'),
              label: _languageName(code),
            ),
        ],
      ),
    );
    _dropFocus();
    if (picked == null || !mounted) return;
    await ref.read(localeControllerProvider.notifier).setLocale(Locale(picked));
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final pinTerms = MediaQuery.textScalerOf(context).scale(16) / 16 <= 1.5;
    final isLoading = _emailMode
        ? authState is AuthSigningIn
        : authState is AuthRequestingOtp;

    ref.listen<AuthState>(authNotifierProvider, (previous, next) {
      if (next is AuthError) {
        _show(next.message, isError: true);
      }
      final arrivedWithExpiredSession =
          next is AuthUnauthenticated &&
          next.reason != null &&
          (previous == null || previous is! AuthUnauthenticated);
      if (arrivedWithExpiredSession) {
        _show(sgL10n(context).authSessionExpired, isError: true);
      }
    });

    final layout = SgLayout.current;
    final l = sgL10n(context);
    _keepButtonVisible();
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final market = ref.watch(marketConfigProvider);
    // Same values as the rider's sign-in (24 sides, 16 top, 32 under the top
    // row); only the dark tile and the DRIVER pill differ.
    final side = SgLayout.sideInset(context, SgSpace.s5);
    return Scaffold(
      body: SafeArea(
        child: SgContentColumn(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The top row is fixed: it stays put with the keyboard open.
              Padding(
                padding: EdgeInsets.fromLTRB(side, SgSpace.s4, side, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SgBrandLockup(badgeSize: _badgeSize(layout)),
                            const SizedBox(width: SgSpace.s2),
                            Container(
                              key: const Key('login_driver_pill'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: SgNoir.amber,
                                borderRadius: BorderRadius.circular(
                                  SgRadius.pill,
                                ),
                              ),
                              child: Text(
                                l.shellDriverBadge,
                                style: SgText.small.copyWith(
                                  color: SgNoir.onAmber,
                                  fontWeight: FontWeight.w600,
                                  height: 1.2,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('login_language_button'),
                      tooltip: l.languageTitle,
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      onPressed: _openLanguageSheet,
                      icon: Icon(
                        Icons.language,
                        color: SgColors.inkMuted,
                        size: 24,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    side,
                    SgSpace.s4,
                    side,
                    SgSpace.s4,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: SgSpace.s6),
                      if ((authState is AuthUnauthenticated &&
                              authState.accountDeleted) ||
                          (authState is! AuthAuthenticated &&
                              AccountDeletedNotice.pending)) ...[
                        Container(
                          key: const Key('login_account_deleted'),
                          padding: const EdgeInsets.all(SgSpace.s3),
                          decoration: BoxDecoration(
                            color: SgColors.bg100,
                            borderRadius: BorderRadius.circular(SgRadius.md),
                            border: Border.all(color: SgColors.line),
                          ),
                          child: Text(l.accountDeleted, style: SgText.body),
                        ),
                        const SizedBox(height: SgSpace.s4),
                      ],
                      Text(
                        _emailMode
                            ? l.loginEmailHeadline
                            : _signUp
                            ? l.loginSignUpHeading
                            : l.loginEnterMobileHeading,
                        key: const Key('login_heading'),
                        style: SgText.title,
                      ),
                      const SizedBox(height: SgSpace.s3),
                      if (_emailMode)
                        _emailForm(isLoading, keyboardOpen)
                      else
                        _mobileForm(isLoading, keyboardOpen, market),
                      // At very large text (iOS accessibility sizes reach ~3x) a
                      // pinned terms line hides the form; it scrolls with it instead.
                      if (!pinTerms) ...[
                        const SizedBox(height: SgSpace.s4),
                        const _TermsLine(),
                      ],
                    ],
                  ),
                ),
              ),
              if (!keyboardOpen && pinTerms)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    SgSpace.s5,
                    SgSpace.s2,
                    SgSpace.s5,
                    SgSpace.s4,
                  ),
                  child: const _TermsLine(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// The rider's brand tile size: 40, 32 on a short window, 48 on a tablet.
  double _badgeSize(SgLayout layout) =>
      layout.short ? 32 : (layout.tablet ? 48 : 40);

  /// The rider's primary button height: 56, 52 compact, 48 short, 60 tablet.
  double _buttonHeight(SgLayout layout) => layout.tablet
      ? 60
      : layout.short
      ? 48
      : layout.compact
      ? 52
      : 56;

  Widget _mobileForm(bool isLoading, bool keyboardOpen, MarketConfig market) {
    final l = sgL10n(context);
    final layout = SgLayout.current;
    final country = SignInCountry.fromIso(market.countryCode);
    final numberStyle = SgText.title.copyWith(
      fontSize: SgText.sizeTitle,
      height: 26 / 20,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Form(
      key: _phoneFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            constraints: BoxConstraints(minHeight: layout.short ? 56 : 64),
            decoration: BoxDecoration(
              color: SgColors.bg200,
              border: Border.all(color: SgColors.lineStrong),
              borderRadius: BorderRadius.circular(SgRadius.md),
            ),
            child: Row(
              children: [
                InkWell(
                  key: const Key('login_country_prefix'),
                  onTap: _openCountrySheet,
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(SgRadius.md),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      SgSpace.s3,
                      SgSpace.s2,
                      SgSpace.s2,
                      SgSpace.s2,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(country.flag, style: SgText.title),
                          const SizedBox(width: SgSpace.s2),
                          Text(country.dialPrefix, style: numberStyle),
                          Icon(
                            Icons.arrow_drop_down,
                            color: SgColors.inkMuted,
                            size: 24,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Container(
                  width: 1,
                  height: layout.short ? 28 : 32,
                  color: SgColors.line,
                ),
                Expanded(
                  child: TextFormField(
                    key: const Key('login_phone_field'),
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(10),
                    ],
                    autofillHints: const [
                      AutofillHints.telephoneNumberNational,
                    ],
                    style: numberStyle,
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      filled: false,
                      hintText: country.dialPrefix == '+1'
                          ? '(208) 555-0123'
                          : l.loginMobileLabel,
                      hintStyle: SgText.body.copyWith(
                        color: SgColors.inkSubtle,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: SgSpace.s3,
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return l.loginPhoneRequired;
                      }
                      if (value.length != 10 ||
                          !RegExp(r'^\d+$').hasMatch(value)) {
                        return l.loginPhoneInvalid;
                      }
                      return null;
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: SgSpace.s3),
          KeyedSubtree(
            key: _sendKey,
            child: PrimaryButton(
              text: l.loginContinue,
              height: _buttonHeight(layout),
              isLoading: isLoading,
              onPressed: isLoading ? () {} : _submitPhone,
            ),
          ),
          const SizedBox(height: SgSpace.s3),
          // The SMS consent line is a US (+1) requirement; India does not show it.
          if (market.dialPrefix == '+1') ...[
            Text(
              l.loginDataRates,
              key: const Key('login_sms_consent'),
              textAlign: TextAlign.center,
              style: SgText.small.copyWith(
                fontSize: SgText.sizeSmall,
                height: 1.4,
              ),
            ),
            const SizedBox(height: SgSpace.s1),
          ],
          const SizedBox(height: SgSpace.s1),
          // Email is for signing in only; a new driver signs up with a number.
          if (!_signUp)
            _linkButton(
              key: const Key('login_use_email'),
              text: l.loginUseEmail,
              onPressed: () => setState(() => _emailMode = true),
            ),
          _linkButton(
            key: Key(_signUp ? 'login_sign_in_link' : 'login_sign_up_link'),
            text: _signUp ? l.loginHaveAccount : l.loginSignUpLink,
            onPressed: () => setState(() => _signUp = !_signUp),
          ),
        ],
      ),
    );
  }

  Widget _linkButton({
    required Key key,
    required String text,
    required VoidCallback onPressed,
  }) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton(
      key: key,
      style: TextButton.styleFrom(
        minimumSize: const Size(0, kSgTouch),
        padding: EdgeInsets.zero,
      ),
      onPressed: onPressed,
      child: Text(
        text,
        style: SgText.body.copyWith(
          color: SgColors.goldText,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );

  Widget _emailForm(bool isLoading, bool keyboardOpen) {
    final layout = SgLayout.current;
    final l = sgL10n(context);
    return Form(
      key: _emailFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.username],
            autocorrect: false,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: l.loginEmailLabel,
              labelStyle: const TextStyle(height: 1.6),
              border: const OutlineInputBorder(),
            ),
            validator: (value) {
              final email = value?.trim() ?? '';
              if (email.isEmpty) return l.loginEmailRequired;
              // Deliberately permissive: the server is the authority on
              // which addresses exist, and a clever client-side pattern
              // only ever rejects somebody's real address.
              if (!email.contains('@') || !email.contains('.')) {
                return l.loginEmailInvalid;
              }
              return null;
            },
          ),
          SizedBox(height: layout.block),
          TextFormField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            autofillHints: const [AutofillHints.password],
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => isLoading ? null : _submitEmail(),
            decoration: InputDecoration(
              labelText: l.loginPasswordLabel,
              labelStyle: const TextStyle(height: 1.6),
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePassword ? Icons.visibility : Icons.visibility_off,
                ),
                tooltip: _obscurePassword
                    ? l.loginShowPassword
                    : l.loginHidePassword,
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return l.loginPasswordRequired;
              }
              return null;
            },
          ),
          SizedBox(height: keyboardOpen ? 8 : layout.section),
          KeyedSubtree(
            key: _sendKey,
            child: PrimaryButton(
              text: l.loginSignIn,
              isLoading: isLoading,
              onPressed: isLoading ? () {} : _submitEmail,
            ),
          ),
          const SizedBox(height: SgSpace.s2),
          TextButton(
            onPressed: isLoading ? null : _forgotPassword,
            child: Text(l.loginForgotPassword),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('login_use_mobile'),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, kSgTouch),
                padding: EdgeInsets.zero,
              ),
              onPressed: () => setState(() => _emailMode = false),
              child: Text(
                l.loginUseMobile,
                style: SgText.body.copyWith(
                  color: SgColors.goldText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Choice<T> {
  const _Choice({required this.value, required this.key, required this.label});
  final T value;
  final Key key;
  final String label;
}

/// A bottom sheet with a title and a few rows; the chosen row is ticked and
/// popping returns its value.
class _ChoiceSheet<T> extends StatelessWidget {
  const _ChoiceSheet({
    required this.title,
    required this.selected,
    required this.options,
  });

  final String title;
  final T selected;
  final List<_Choice<T>> options;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
          for (final o in options)
            ListTile(
              key: o.key,
              title: Text(o.label),
              trailing: o.value == selected
                  ? Icon(Icons.check, color: SgColors.goldText)
                  : null,
              onTap: () => Navigator.of(context).pop(o.value),
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

/// "By continuing you agree to the Driver terms and Privacy Policy." with the
/// two names as links. One translated sentence with two slots, so each
/// language keeps its own word order.
class _TermsLine extends StatefulWidget {
  const _TermsLine();

  @override
  State<_TermsLine> createState() => _TermsLineState();
}

class _TermsLineState extends State<_TermsLine> {
  final _terms = TapGestureRecognizer();
  final _privacy = TapGestureRecognizer();

  @override
  void initState() {
    super.initState();
    PolicyLink find(String path) =>
        kDriverPolicyLinks.firstWhere((l) => l.path == path);
    _terms.onTap = () => openPolicy(find('/driver-terms'));
    _privacy.onTap = () => openPolicy(find('/privacy'));
  }

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const a = '\u0001';
    const b = '\u0002';
    final line = sgL10n(context).loginTermsLine(a, b);
    final plain = SgText.small.copyWith(height: 1.5);
    final link = plain.copyWith(
      color: SgColors.goldText,
      fontWeight: FontWeight.w600,
    );
    final spans = <InlineSpan>[];
    var rest = line;
    while (rest.isNotEmpty) {
      final ia = rest.indexOf(a);
      final ib = rest.indexOf(b);
      final next = [
        ia,
        ib,
      ].where((i) => i >= 0).fold<int>(-1, (m, i) => m < 0 || i < m ? i : m);
      if (next < 0) {
        spans.add(TextSpan(text: rest));
        break;
      }
      if (next > 0) spans.add(TextSpan(text: rest.substring(0, next)));
      final isTerms = next == ia;
      spans.add(
        TextSpan(
          text: isTerms
              ? sgStrings().txDriverTerms
              : sgStrings().txPrivacyPolicy,
          style: link,
          recognizer: isTerms ? _terms : _privacy,
        ),
      );
      rest = rest.substring(next + 1);
    }
    return Text.rich(
      TextSpan(style: plain, children: spans),
      key: const Key('login_terms_line'),
      textAlign: TextAlign.center,
    );
  }
}
