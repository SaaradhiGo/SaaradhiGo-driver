import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:saaradhigo_driver/ui/sg_l10n.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../shared/widgets/bottom_sheet_container.dart';
import '../../../../shared/widgets/buttons.dart';
import '../../../requirements/requirements_api.dart';
import '../providers/earnings_providers.dart';
import 'package:saaradhigo_driver/ui/sg_text.dart';
import 'withdraw_options.dart';

class WithdrawalRequestBottomSheet extends ConsumerStatefulWidget {
  const WithdrawalRequestBottomSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const WithdrawalRequestBottomSheet(),
    );
  }

  @override
  ConsumerState<WithdrawalRequestBottomSheet> createState() =>
      _WithdrawalRequestBottomSheetState();
}

class _WithdrawalRequestBottomSheetState
    extends ConsumerState<WithdrawalRequestBottomSheet> {
  final TextEditingController _amountController = TextEditingController();
  String? _validationError;

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  void _onQuickAmountSelected(double amount) {
    _amountController.text = amountText(amount);
    _validate(amount);
  }

  void _validate(double? value) {
    final balanceState = ref.read(earningsNotifierProvider).withdrawalBalance;
    final minAmount = balanceState?.minimumWithdrawal ?? 0.0;
    final currency = balanceState?.currency;
    final availBalance = balanceState?.availableBalance ?? 0.0;

    final amt = value ?? double.tryParse(_amountController.text) ?? 0.0;

    setState(() {
      if (amt <= 0) {
        _validationError = sgStrings().txEnterAValidWithdrawal;
      } else if (amt < minAmount) {
        _validationError = sgStrings().ixMinWithdrawalAmount(
          formatThreshold(minAmount, currency),
        );
      } else if (amt > availBalance) {
        _validationError = sgStrings().ixAmountExceeds(
          formatMoney(availBalance, currency),
        );
      } else {
        _validationError = null;
      }
    });
  }

  Future<void> _submit() async {
    final amt = double.tryParse(_amountController.text) ?? 0.0;
    _validate(amt);
    if (_validationError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_validationError!),
          backgroundColor: AppColors.error,
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    final success = await ref
        .read(earningsNotifierProvider.notifier)
        .requestWithdrawal(amt);

    if (success && mounted) {
      // Capture the messenger before popping: after `pop()` this sheet's own
      // context is deactivated, and using it for `ScaffoldMessenger.of` would
      // throw a "Looking up a deactivated widget's ancestor" error.
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            sgStrings().ixWithdrawalSubmitted(
              formatMoney(
                amt,
                ref.read(earningsNotifierProvider).withdrawalBalance?.currency,
              ),
            ),
            style: AppTypography.bodyMd.copyWith(color: AppColors.darkText),
          ),
          backgroundColor: AppColors.primary,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = sgL10n(context);
    final state = ref.watch(earningsNotifierProvider);
    final balance = state.withdrawalBalance;
    final availBalance = balance?.availableBalance ?? 0.0;
    final minAmount = balance?.minimumWithdrawal ?? 0.0;
    final currency = balance?.currency;
    // Shown ONLY when the server charges a fee, and exactly as the server says.
    final feeDisplay = balance?.feeDisplay;
    // Round 6: the reason a withdrawal would be refused, before Confirm.
    final block = balance == null
        ? null
        : withdrawBlockOf(
            l,
            balance,
            // Only the not-active reason needs the payout step.
            payoutSetup: balance.blockCode == 'PAYOUTS_NOT_ACTIVE'
                ? ref.watch(payoutSetupProvider)
                : null,
          );
    final canEnter = balance != null && block == null;
    final quick = quickAmounts(availBalance, minAmount);
    final nextLine = balance == null || (block?.payoutBlock ?? false)
        ? null
        : nextPayoutLine(l, balance);
    final earlyLine = balance == null || block != null
        ? null
        : earlyFeeLine(l, balance);

    return BottomSheetContainer(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          0,
          AppSpacing.md,
          MediaQuery.of(context).viewInsets.bottom + AppSpacing.md,
        ),
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      l.wdTitle,
                      style: AppTypography.headlineSm.copyWith(
                        color: AppColors.onBackground,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, color: AppColors.onSurfaceVariant),
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).closeButtonTooltip,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),

              // Balance
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(
                    color: AppColors.primaryContainer.withValues(alpha: 0.3),
                  ),
                ),
                child: Column(
                  children: [
                    Text(
                      l.wdAvailable,
                      textAlign: TextAlign.center,
                      style: AppTypography.bodyMd.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        formatMoney(availBalance, currency),
                        key: const Key('withdraw_balance'),
                        maxLines: 1,
                        style: AppTypography.displayLg.copyWith(
                          color: AppColors.primaryText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),

              if (block != null) ...[
                _BlockCard(block: block),
                const SizedBox(height: AppSpacing.md),
              ],

              if (canEnter) ...[
                Text(
                  l.wdQuickAmounts,
                  style: AppTypography.bodyMd.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    for (final v in quick) ...[
                      Expanded(
                        child: _QuickChip(
                          key: Key('withdraw_quick_${amountText(v)}'),
                          label: formatMoney(v, currency, decimals: 0),
                          onTap: () => _onQuickAmountSelected(v),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                    ],
                    Expanded(
                      child: _QuickChip(
                        key: const Key('withdraw_quick_max'),
                        label: l.wdMax,
                        onTap: () => _onQuickAmountSelected(availBalance),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),

                // Custom Amount TextField
                TextField(
                  controller: _amountController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(
                      RegExp(r'^\d+\.?\d{0,2}'),
                    ),
                  ],
                  style: AppTypography.displayLg.copyWith(
                    color: AppColors.onBackground,
                    fontSize: SgText.sizeHeading,
                  ),
                  onChanged: (_) => _validate(null),
                  decoration: InputDecoration(
                    labelText: currency == null
                        ? l.txWithdrawalAmount
                        : l.ixWithdrawalAmountCur(
                            currencySymbol(currency).trim(),
                          ),
                    labelStyle: AppTypography.bodyMd.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                    prefixIcon: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        currencySymbol(currency).trim(),
                        style: AppTypography.bodyMd.copyWith(
                          color: AppColors.primaryText,
                          fontSize: SgText.sizeTitle,
                        ),
                      ),
                    ),
                    errorText: _validationError ?? state.errorMessage,
                    errorMaxLines: 3,
                    filled: true,
                    fillColor: AppColors.surfaceContainer,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      borderSide: BorderSide(color: AppColors.outlineVariant),
                    ),
                  ),
                ),
                if (minAmount > 0) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    l.ixMinWithdrawalIs(formatThreshold(minAmount, currency)),
                    style: AppTypography.bodyMd.copyWith(
                      color: AppColors.onSurfaceVariant,
                      fontSize: SgText.sizeSmall,
                    ),
                  ),
                ],
              ],
              // The fee on its own line, in the server's words, before the
              // driver confirms. Nothing when the server charges none.
              if (canEnter && feeDisplay != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Container(
                  key: const Key('withdraw_fee'),
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainer,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(color: AppColors.outlineVariant),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        l.txTransferFee,
                        style: AppTypography.bodyMd.copyWith(
                          color: AppColors.onBackground,
                        ),
                      ),
                      Text(
                        feeDisplay,
                        style: AppTypography.bodyMd.copyWith(
                          color: AppColors.primaryText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              // When the driver is paid anyway, and what withdrawing early
              // costs: the server's day and provider, never a guess.
              if (nextLine != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  nextLine,
                  key: const Key('withdraw_next_payout'),
                  style: AppTypography.bodyMd.copyWith(
                    color: AppColors.onBackground,
                    fontSize: SgText.sizeSmall,
                  ),
                ),
              ],
              if (earlyLine != null) ...[
                const SizedBox(height: 4),
                Text(
                  earlyLine,
                  key: const Key('withdraw_early_fee'),
                  style: AppTypography.bodyMd.copyWith(
                    color: AppColors.onSurfaceVariant,
                    fontSize: SgText.sizeSmall,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),

              // Off while anything is in the way or the balance is unknown.
              PrimaryButton(
                key: const Key('withdraw_confirm'),
                text: state.isSubmittingWithdrawal ? l.wdSending : l.wdConfirm,
                isLoading: state.isSubmittingWithdrawal,
                onPressed: canEnter && !state.isSubmittingWithdrawal
                    ? _submit
                    : null,
              ),
              const SizedBox(height: AppSpacing.md),
            ],
          ),
        ),
      ),
    );
  }
}

/// The reason in plain words, and the fix as a button when it is the driver's.
class _BlockCard extends StatelessWidget {
  const _BlockCard({required this.block});

  final WithdrawBlock block;

  @override
  Widget build(BuildContext context) {
    final route = block.route;
    final action = block.action;
    return Container(
      key: const Key('withdraw_block'),
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, color: AppColors.onSurfaceVariant),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  block.text,
                  key: const Key('withdraw_block_text'),
                  style: AppTypography.bodyMd.copyWith(
                    color: AppColors.onBackground,
                  ),
                ),
              ),
            ],
          ),
          if (action != null && route != null) ...[
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton(
              key: const Key('withdraw_block_action'),
              onPressed: () {
                final router = GoRouter.of(context);
                Navigator.of(context).pop();
                router.push(route);
              },
              child: Text(action, textAlign: TextAlign.center),
            ),
          ],
        ],
      ),
    );
  }
}

/// One quick amount: never wraps, shrinks to fit instead.
class _QuickChip extends StatelessWidget {
  const _QuickChip({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
        side: BorderSide(
          color: AppColors.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      onPressed: onTap,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          maxLines: 1,
          softWrap: false,
          style: AppTypography.dataMono.copyWith(color: AppColors.primaryText),
        ),
      ),
    );
  }
}
