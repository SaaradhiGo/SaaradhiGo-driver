import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../ui/sg_l10n.dart';
import '../../ui/sg_tokens.dart';
import '../auth/presentation/providers/auth_notifier.dart';

/// Asks "Sign out?" and, on yes, signs out with the same logic the profile uses
/// (`AuthNotifier.logout`); the router then returns to the sign-in screen.
Future<void> confirmSignOut(BuildContext context, WidgetRef ref) async {
  final l = sgStrings();
  final yes = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      key: const Key('signout_dialog'),
      title: Text(l.signOutConfirmTitle),
      content: Text(l.signOutConfirmBody),
      actions: [
        TextButton(
          key: const Key('signout_cancel'),
          onPressed: () => Navigator.pop(c, false),
          child: Text(l.cmCancel),
        ),
        TextButton(
          key: const Key('signout_confirm'),
          onPressed: () => Navigator.pop(c, true),
          child: Text(l.txSignOut, style: TextStyle(color: SgColors.danger)),
        ),
      ],
    ),
  );
  if (yes == true) await ref.read(authNotifierProvider.notifier).logout();
}

/// The app-bar menu every onboarding step carries: a way out at any point.
class SignOutMenu extends ConsumerWidget {
  const SignOutMenu({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = sgStrings();
    return PopupMenuButton<String>(
      key: const Key('signout_menu'),
      icon: const Icon(Icons.more_vert),
      onSelected: (v) {
        if (v == 'signout') confirmSignOut(context, ref);
        if (v == 'delete') context.push('/profile/delete');
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'signout',
          key: const Key('signout_menu_item'),
          child: Text(l.txSignOut),
        ),
        PopupMenuItem(
          value: 'delete',
          key: const Key('delete_menu_item'),
          child: Text(l.delTitle),
        ),
      ],
    );
  }
}

/// A plain, visible Sign out for screens with room for it.
class SignOutButton extends ConsumerWidget {
  const SignOutButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = sgStrings();
    return Center(
      child: TextButton.icon(
        key: const Key('signout_button'),
        onPressed: () => confirmSignOut(context, ref),
        icon: const Icon(Icons.logout_rounded, size: 18),
        label: Text(l.txSignOut),
      ),
    );
  }
}

/// A driver still in setup can delete the account too (Play policy).
class DeleteAccountLink extends StatelessWidget {
  const DeleteAccountLink({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: TextButton(
      key: const Key('delete_account_link'),
      onPressed: () => context.push('/profile/delete'),
      child: Text(
        sgStrings().delTitle,
        style: TextStyle(color: SgColors.danger),
      ),
    ),
  );
}
