import 'package:flutter/material.dart';
import '../../requirements/sign_out_menu.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/failures.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../ui/sg_brand.dart';
import '../../../ui/sg_l10n.dart';
import '../../../ui/sg_layout.dart';
import '../../../ui/sg_text.dart';
import '../../../ui/sg_tokens.dart';
import 'providers/auth_notifier.dart';
import '../../../ui/sg_banner.dart';

/// Whether [user] still owes the sign-up details (a usable name and an email).
/// A driver who killed the app between the code and this screen owes them on
/// the next launch, so the router asks this before onboarding.
bool owesSignupDetails(String? fullName, String? email) =>
    (fullName ?? '').trim().length < 2 ||
    RegExp(r'^[0-9+\- ]+$').hasMatch((fullName ?? '').trim()) ||
    (email ?? '').trim().isEmpty;

/// First name, last name and email, all required, between the sign-up code and
/// onboarding. Saves the name, then links the email and sends the
/// verification link; onboarding follows (the router moves on once the
/// account carries both).
class SignupDetailsScreen extends ConsumerStatefulWidget {
  const SignupDetailsScreen({super.key});

  @override
  ConsumerState<SignupDetailsScreen> createState() =>
      _SignupDetailsScreenState();
}

class _SignupDetailsScreenState extends ConsumerState<SignupDetailsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _email = TextEditingController();
  final _emailField = GlobalKey<FormFieldState<String>>();
  bool _busy = false;

  /// A server answer for the email field (in use, invalid). Cleared on edit.
  String? _emailError;

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() => _emailError = null);
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    final l = sgL10n(context);
    try {
      await ref
          .read(authNotifierProvider.notifier)
          .saveSignupDetails(
            firstName: _first.text,
            lastName: _last.text,
            email: _email.text,
          );
      // The router sees the completed account and moves on to onboarding.
      if (mounted) setState(() => _busy = false);
    } on EmailInUseFailure catch (e) {
      _fail(emailError: e.message);
    } on ValidationFailure catch (e) {
      _fail(emailError: e.message);
    } on Failure {
      _fail(snack: l.signupSaveFailed);
    } catch (_) {
      _fail(snack: l.signupSaveFailed);
    }
  }

  void _fail({String? emailError, String? snack}) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _emailError = emailError;
    });
    if (emailError != null) _formKey.currentState!.validate();
    if (snack != null) {
      showSgBanner(context, snack);
    }
  }

  String? _required(String? v, String message) =>
      (v ?? '').trim().isEmpty ? message : null;

  @override
  Widget build(BuildContext context) {
    final l = sgL10n(context);
    final side = SgLayout.sideInset(context, SgSpace.s5);
    final layout = SgLayout.current;
    return Scaffold(
      body: SafeArea(
        child: SgContentColumn(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(side, SgSpace.s4, side, SgSpace.s4),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SgBrandLockup(badgeSize: 32),
                  ),
                  const SizedBox(height: SgSpace.s6),
                  Text(
                    l.signupDetailsTitle,
                    key: const Key('signup_title'),
                    style: SgText.title,
                  ),
                  const SizedBox(height: SgSpace.s2),
                  Text(l.signupDetailsHint, style: SgText.body),
                  const SizedBox(height: SgSpace.s5),
                  TextFormField(
                    key: const Key('signup_first_name'),
                    controller: _first,
                    textCapitalization: TextCapitalization.words,
                    autofillHints: const [AutofillHints.givenName],
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: l.signupFirstName,
                      border: const OutlineInputBorder(),
                    ),
                    validator: (v) => _required(v, l.signupFirstNameRequired),
                  ),
                  SizedBox(height: layout.block),
                  TextFormField(
                    key: const Key('signup_last_name'),
                    controller: _last,
                    textCapitalization: TextCapitalization.words,
                    autofillHints: const [AutofillHints.familyName],
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: l.signupLastName,
                      border: const OutlineInputBorder(),
                    ),
                    validator: (v) => _required(v, l.signupLastNameRequired),
                  ),
                  SizedBox(height: layout.block),
                  KeyedSubtree(
                    key: const Key('signup_email'),
                    child: TextFormField(
                      key: _emailField,
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      autocorrect: false,
                      textInputAction: TextInputAction.done,
                      onChanged: (_) {
                        if (_emailError != null) {
                          setState(() => _emailError = null);
                          _emailField.currentState?.validate();
                        }
                      },
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: l.signupEmail,
                        border: const OutlineInputBorder(),
                      ),
                      validator: (v) {
                        final email = (v ?? '').trim();
                        if (email.isEmpty) return l.signupEmailRequired;
                        if (!_emailShape.hasMatch(email)) {
                          return l.signupEmailInvalid;
                        }
                        return _emailError;
                      },
                    ),
                  ),
                  SizedBox(height: layout.section),
                  PrimaryButton(
                    key: const Key('signup_continue'),
                    text: l.loginContinue,
                    isLoading: _busy,
                    onPressed: _busy ? () {} : _submit,
                  ),
                  const SizedBox(height: SgSpace.s2),
                  const SignOutButton(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static final _emailShape = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');
}
