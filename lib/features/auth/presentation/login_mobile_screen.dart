import '../../about/about_screen.dart'
    show PolicyLink, kDriverPolicyLinks, openPolicy;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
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
    if (store.source != 'built-in') return;
    final country = await ref.read(deviceCountryProvider.future);
    if (!mounted || store.source != 'built-in') return;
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
      ref.read(authNotifierProvider.notifier).requestOtp(phone);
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
      ),
    );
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

  Future<void> _openLanguageSheet() async {
    final current = ref.read(localeControllerProvider).languageCode;
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => _ChoiceSheet<String>(
        title: sgL10n(sheet).languageTitle,
        selected: current,
        options: const [
          _Choice(value: 'te', key: Key('language_option_te'), label: 'తెలుగు'),
          _Choice(value: 'hi', key: Key('language_option_hi'), label: 'हिन्दी'),
          _Choice(
            value: 'en',
            key: Key('language_option_en'),
            label: 'English',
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
    // With the keyboard up there is room for the field and the button only:
    // drop the mark so nothing is left half-cut at the top.
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final market = ref.watch(marketConfigProvider);
    final gutter = SgLayout.sideInset(context, layout.gutter);
    return Scaffold(
      body: SafeArea(
        child: SgContentColumn(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The top row stays with the keyboard open: logo, DRIVER, globe.
              Padding(
                padding: EdgeInsets.only(
                  left: gutter,
                  right: gutter > 8 ? gutter - 8 : 0,
                  top: 4,
                ),
                child: Row(
                  children: [
                    const Flexible(child: SgBrandLockup(badgeSize: 36)),
                    const SizedBox(width: 8),
                    Container(
                      key: const Key('login_driver_pill'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: SgNoir.amber,
                        borderRadius: BorderRadius.circular(SgRadius.pill),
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
                    const Spacer(),
                    IconButton(
                      key: const Key('login_language_button'),
                      tooltip: l.languageTitle,
                      constraints: BoxConstraints(
                        minWidth: layout.touch,
                        minHeight: layout.touch,
                      ),
                      onPressed: _openLanguageSheet,
                      icon: const Icon(Icons.language, size: 22),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: CustomScrollView(
                  slivers: [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          gutter,
                          keyboardOpen ? 4 : layout.section,
                          gutter,
                          0,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              _emailMode
                                  ? l.loginEmailHeadline
                                  : l.loginEnterMobileHeading,
                              key: const Key('login_heading'),
                              textAlign: TextAlign.start,
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                            SizedBox(
                              height: keyboardOpen ? 12 : layout.section,
                            ),
                            if (_emailMode)
                              _emailForm(isLoading, keyboardOpen)
                            else
                              _mobileForm(isLoading, keyboardOpen, market),
                            const Spacer(),
                            SizedBox(height: layout.block),
                            const _TermsLine(),
                            SizedBox(height: layout.block),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _mobileForm(bool isLoading, bool keyboardOpen, MarketConfig market) {
    final l = sgL10n(context);
    final layout = SgLayout.current;
    final country = SignInCountry.fromIso(market.countryCode);
    return Form(
      key: _phoneFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            key: const Key('login_phone_field'),
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            maxLength: 10,
            decoration: InputDecoration(
              hintText: l.loginMobileLabel,
              counterText: '',
              border: const OutlineInputBorder(),
              prefixIcon: InkWell(
                key: const Key('login_country_prefix'),
                borderRadius: BorderRadius.circular(SgRadius.md),
                onTap: _openCountrySheet,
                child: Padding(
                  padding: const EdgeInsets.only(left: 12, right: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(country.flag, style: SgText.body),
                      const SizedBox(width: 6),
                      Text(
                        country.dialPrefix,
                        style: SgText.body.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Icon(Icons.arrow_drop_down, size: 22),
                    ],
                  ),
                ),
              ),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return l.loginPhoneRequired;
              }
              if (value.length != 10 || !RegExp(r'^\d+$').hasMatch(value)) {
                return l.loginPhoneInvalid;
              }
              return null;
            },
          ),
          SizedBox(height: keyboardOpen ? 8 : layout.section),
          KeyedSubtree(
            key: _sendKey,
            child: PrimaryButton(
              text: l.loginContinue,
              isLoading: isLoading,
              onPressed: isLoading ? () {} : _submitPhone,
            ),
          ),
          // The SMS consent line is a US (+1) requirement; India does not show it.
          if (market.dialPrefix == '+1') ...[
            const SizedBox(height: SgSpace.s2),
            Text(
              l.loginDataRates,
              key: const Key('login_sms_consent'),
              textAlign: TextAlign.center,
              style: SgText.small.copyWith(height: 1.4),
            ),
          ],
          const SizedBox(height: SgSpace.s2),
          Center(
            child: TextButton(
              key: const Key('login_use_email'),
              onPressed: () => setState(() => _emailMode = true),
              child: Text(
                l.loginUseEmail,
                style: SgText.small.copyWith(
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
          Center(
            child: TextButton(
              key: const Key('login_use_mobile'),
              onPressed: () => setState(() => _emailMode = false),
              child: Text(
                l.loginUseMobile,
                style: SgText.small.copyWith(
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
