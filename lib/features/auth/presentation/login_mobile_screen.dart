import '../../about/about_screen.dart' show kDriverPolicyLinks, openPolicy;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../ui/sg_text.dart';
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
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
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
      _show('Enter your email address first, then tap Forgot password.');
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
        _show('Could not reach the server. Check your connection and retry.');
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

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: SgSpace.s6),
            const Center(child: SgBrandMark(size: 112)),
            const SizedBox(height: SgSpace.s5),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: SgSpace.s4),
              child: Container(
                height: 44,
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
                  tabs: const [
                    Tab(text: 'Mobile'),
                    Tab(text: 'Email'),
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
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.margin),
      child: Form(
        key: _phoneFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Drive with SaaradhiGo',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Enter your mobile number. We will text you a code.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.lg),
            DropdownButtonFormField<SignInCountry>(
              // Keyed by market so the field follows a market change that did
              // not come from this picker (the device-country default).
              key: ValueKey('login_country_${selected.code}'),
              initialValue: selected,
              decoration: InputDecoration(
                labelText: sgL10n(context).loginCountryLabel,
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
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              maxLength: 10,
              decoration: InputDecoration(
                labelText: 'Mobile number',
                prefixText: '${ref.watch(marketConfigProvider).dialPrefix} ',
                border: const OutlineInputBorder(),
              ),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Please enter your mobile number';
                }
                if (value.length != 10 || !RegExp(r'^\d+$').hasMatch(value)) {
                  return 'Please enter a valid 10-digit number';
                }
                return null;
              },
            ),
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(
              text: 'Send code',
              isLoading: isLoading,
              onPressed: isLoading ? () {} : _submitPhone,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              "We'll text you a one-time code. Msg & data rates may apply.",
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
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.margin),
      child: Form(
        key: _emailFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Sign in with email',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Use the address your account was registered with.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.lg),
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.username],
              autocorrect: false,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Email',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final email = value?.trim() ?? '';
                if (email.isEmpty) return 'Please enter your email address';
                // Deliberately permissive: the server is the authority on
                // which addresses exist, and a clever client-side pattern
                // only ever rejects somebody's real address.
                if (!email.contains('@') || !email.contains('.')) {
                  return 'Please enter a valid email address';
                }
                return null;
              },
            ),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              autofillHints: const [AutofillHints.password],
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => isLoading ? null : _submitEmail(),
              decoration: InputDecoration(
                labelText: 'Password',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePassword ? Icons.visibility : Icons.visibility_off,
                  ),
                  tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
              ),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Please enter your password';
                }
                return null;
              },
            ),
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(
              text: 'Sign in',
              isLoading: isLoading,
              onPressed: isLoading ? () {} : _submitEmail,
            ),
            const SizedBox(height: AppSpacing.sm),
            TextButton(
              onPressed: isLoading ? null : _forgotPassword,
              child: const Text('Forgot password?'),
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
