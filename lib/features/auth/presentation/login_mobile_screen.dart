import '../../about/about_screen.dart' show kDriverPolicyLinks, openPolicy;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../ui/sg_text.dart';
import '../../../ui/sg_layout.dart';
import '../../../ui/sg_tokens.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../core/market/device_country.dart';
import '../../../core/market/market_providers.dart';
import 'providers/auth_notifier.dart';
import 'providers/auth_state.dart';
import 'package:saaradhigo_driver/ui/sg_brand.dart';
import '../../../ui/sg_l10n.dart';

/// The login screen: phone + OTP, or email + password.
///
/// The mobile tab is the original screen, unchanged -- same `+91` prefix, same
/// ten-digit validation, same `requestOtp` call. The email tab is additive:
/// an operator can hand a QA driver an address and a password without an SMS
/// reaching a real phone, and a driver whose SIM is out of service can still
/// get in. Both tabs land on the same session, because the server returns the
/// same envelope for both (asserted in
/// test/auth_contract_conformance_test.dart against its captured output).
class LoginMobileScreen extends ConsumerStatefulWidget {
  const LoginMobileScreen({super.key});

  @override
  ConsumerState<LoginMobileScreen> createState() => _LoginMobileScreenState();
}

class _LoginMobileScreenState extends ConsumerState<LoginMobileScreen>
    with SingleTickerProviderStateMixin {
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _phoneFormKey = GlobalKey<FormState>();
  final _emailFormKey = GlobalKey<FormState>();

  late final TabController _tabController;
  final _phoneSendKey = GlobalKey();
  final _emailSendKey = GlobalKey();

  /// The inset and tab the form was last brought into view for. The keyboard
  /// opens over many frames, so every change of inset (and every tab switch
  /// while it is open) scrolls again; the last one, at the settled inset, wins.
  double _handledInset = 0;
  int _handledTab = 0;

  /// With the keyboard open, scroll the active form so its button (and so the
  /// field above it, counter included) sits just above the keyboard.
  void _keepButtonVisible() {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final tab = _tabController.index;
    if (inset <= 0) {
      _handledInset = 0;
      _handledTab = tab;
      return;
    }
    if (inset == _handledInset && tab == _handledTab) return;
    _handledInset = inset;
    _handledTab = tab;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = (_tabController.index == 0 ? _phoneSendKey : _emailSendKey)
          .currentContext;
      if (!mounted || target == null) return;
      Scrollable.ensureVisible(
        target,
        alignment: 1.0,
        duration: const Duration(milliseconds: 100),
      );
    });
  }
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this)
      ..addListener(() {
        if (!_tabController.indexIsChanging && mounted) setState(() {});
      });
    _startOnDeviceCountry();
  }

  /// A fresh install (no cached or chosen market) starts on the SIM / locale
  /// country. A returning driver keeps the market they already had.
  Future<void> _startOnDeviceCountry() async {
    final store = ref.read(marketConfigStoreProvider);
    if (store.source != 'built-in') return;
    final country = await ref.read(deviceCountryProvider.future);
    if (!mounted || store.source != 'built-in') return;
    await store.selectCountry(country.code);
  }

  void _pickCountry(SignInCountry? country) {
    if (country == null) return;
    ref.read(marketConfigStoreProvider).selectCountry(country.code);
  }

  String _countryName(SignInCountry c) => switch (c) {
    SignInCountry.india => sgL10n(context).loginCountryIndia,
    SignInCountry.usa => sgL10n(context).loginCountryUsa,
  };

  @override
  void dispose() {
    _tabController.dispose();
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

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final isRequestingOtp = authState is AuthRequestingOtp;
    final isSigningIn = authState is AuthSigningIn;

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
    // With the keyboard open the mark shrinks so the fields keep the room.
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    // With the keyboard up there is room for the fields and the button only:
    // drop the mark and the intro so nothing is left half-cut at the top.
    final tightForm = keyboardOpen;
    final hero = tightForm
        ? 0.0
        : keyboardOpen
        ? layout.hero * 0.5
        : layout.hero;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (hero > 0) ...[
              SizedBox(height: layout.block),
              Center(child: SgBrandMark(size: hero)),
            ],
            SizedBox(height: layout.block),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: SgLayout.sideInset(context, layout.gutter),
              ),
              child: Container(
                constraints: BoxConstraints(minHeight: layout.touch - 12),
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: SgColors.bg100,
                  borderRadius: BorderRadius.circular(SgRadius.md),
                  border: Border.all(color: SgColors.line),
                ),
                child: TabBar(
                  controller: _tabController,
                  dividerColor: Colors.transparent,
                  indicatorSize: TabBarIndicatorSize.tab,
                  indicator: BoxDecoration(
                    color: SgColors.bg300,
                    borderRadius: BorderRadius.circular(SgRadius.md - 3),
                  ),
                  labelColor: SgColors.ink,
                  unselectedLabelColor: SgColors.inkMuted,
                  labelStyle: SgText.body.copyWith(fontWeight: FontWeight.w600),
                  tabs: [
                    Tab(text: l.loginTabMobile),
                    Tab(text: l.loginTabEmail),
                  ],
                ),
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _mobileTab(isLoading: isRequestingOtp),
                  _emailTab(isLoading: isSigningIn),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mobileTab({required bool isLoading}) {
    final selected = SignInCountry.fromIso(
      ref.watch(marketConfigProvider).countryCode,
    );
    final layout = SgLayout.current;
    final l = sgL10n(context);
    final tightForm = MediaQuery.viewInsetsOf(context).bottom > 0;
    final market = ref.watch(marketConfigProvider);
    return SingleChildScrollView(
      // The floating label pokes above the field; never slice it at the edge.
      clipBehavior: Clip.none,
      padding: EdgeInsets.symmetric(
        horizontal: SgLayout.sideInset(context, layout.gutter),
        // Room for the floating label (Telugu glyphs are tall) and, with the
        // keyboard up, no scrolling so nothing sits half-cut at the edge.
        vertical: tightForm ? 12 : layout.gutter,
      ),
      child: Form(
        key: _phoneFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!tightForm) ...[
              SizedBox(height: layout.block),
              Text(
                l.loginHeadline,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: SgSpace.s2),
              Text(
                l.loginMobileIntro,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              SizedBox(height: layout.section),
            ],
            DropdownButtonFormField<SignInCountry>(
              // Keyed by market so the field follows a market change that did
              // not come from this picker (the device-country default).
              key: ValueKey('login_country_${selected.code}'),
              initialValue: selected,
              decoration: InputDecoration(
                labelText: sgL10n(context).loginCountryLabel,
                labelStyle: const TextStyle(height: 1.6),
                border: const OutlineInputBorder(),
              ),
              items: [
                for (final c in SignInCountry.values)
                  DropdownMenuItem(
                    value: c,
                    child: Text(
                      '${c.flag} ${_countryName(c)} (${c.dialPrefix})',
                    ),
                  ),
              ],
              onChanged: _pickCountry,
            ),
            SizedBox(height: tightForm ? 8 : layout.block),
            TextFormField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              maxLength: 10,
              decoration: InputDecoration(
                labelText: l.loginMobileLabel,
                labelStyle: const TextStyle(height: 1.6),
                prefixText: '${market.dialPrefix} ',
                border: const OutlineInputBorder(),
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
            SizedBox(height: tightForm ? 8 : layout.section),
            KeyedSubtree(
              key: _phoneSendKey,
              child: PrimaryButton(
                text: l.loginSendCode,
                isLoading: isLoading,
                onPressed: isLoading ? () {} : _submitPhone,
              ),
            ),
            const SizedBox(height: SgSpace.s2),
            // The SMS consent line is a US (+1) requirement; India does not show it.
            if (market.dialPrefix == '+1')
              Text(
                l.smsConsentLine,
                key: const Key('login_sms_consent'),
                textAlign: TextAlign.center,
                style: SgText.small.copyWith(height: 1.4),
              ),
            const _LegalLinks(),
          ],
        ),
      ),
    );
  }

  Widget _emailTab({required bool isLoading}) {
    final layout = SgLayout.current;
    final l = sgL10n(context);
    final tightForm = MediaQuery.viewInsetsOf(context).bottom > 0;
    return SingleChildScrollView(
      // The floating label pokes above the field; never slice it at the edge.
      clipBehavior: Clip.none,
      padding: EdgeInsets.symmetric(
        horizontal: SgLayout.sideInset(context, layout.gutter),
        // Room for the floating label (Telugu glyphs are tall) and, with the
        // keyboard up, no scrolling so nothing sits half-cut at the edge.
        vertical: tightForm ? 12 : layout.gutter,
      ),
      child: Form(
        key: _emailFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!tightForm) ...[
              SizedBox(height: layout.block),
              Text(
                l.loginEmailHeadline,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: SgSpace.s2),
              Text(
                l.loginEmailIntro,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              SizedBox(height: layout.section),
            ],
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
            SizedBox(height: layout.section),
            KeyedSubtree(
              key: _emailSendKey,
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
          ],
        ),
      ),
    );
  }
}

/// "Driver terms" and "Privacy policy" under the sign-in button.
class _LegalLinks extends StatelessWidget {
  const _LegalLinks();

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      children: [
        for (final link in kDriverPolicyLinks.where(
          (l) => l.path == '/driver-terms' || l.path == '/privacy',
        ))
          TextButton(
            key: Key('login_link_${link.path.substring(1)}'),
            onPressed: () => openPolicy(link),
            child: Text(
              link.label,
              style: SgText.small.copyWith(
                color: SgColors.goldText,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }
}
