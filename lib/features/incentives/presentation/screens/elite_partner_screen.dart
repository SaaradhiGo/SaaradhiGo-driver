import 'package:saaradhigo_driver/ui/sg_l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../domain/models/elite_status_model.dart';
import '../../../../shared/widgets/buttons.dart';
import '../../../../shared/widgets/glass_panel.dart';
import '../providers/incentives_providers.dart';
import 'package:saaradhigo_driver/ui/sg_text.dart';

class ElitePartnerScreen extends ConsumerStatefulWidget {
  const ElitePartnerScreen({super.key});

  @override
  ConsumerState<ElitePartnerScreen> createState() => _ElitePartnerScreenState();
}

class _ElitePartnerScreenState extends ConsumerState<ElitePartnerScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(eliteStatusNotifierProvider.notifier).fetchEliteStatus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(eliteStatusNotifierProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: AppColors.primaryText),
          onPressed: () => context.pop(),
        ),
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'SaaradhiGo Elite',
            style: AppTypography.headlineSm.copyWith(
              color: AppColors.primaryText,
            ),
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(child: _buildContent(context, state)),
    );
  }

  Widget _buildContent(BuildContext context, EliteStatusState state) {
    if (state.isLoading) {
      return Center(
        child: CircularProgressIndicator(color: AppColors.primaryText),
      );
    }

    if (state.hasError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.margin),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline_rounded,
                color: AppColors.error,
                size: 48,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                sgStrings().txUnableToLoadElite2,
                style: AppTypography.headlineSm.copyWith(
                  color: AppColors.onBackground,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                state.errorMessage ?? sgStrings().txPleaseCheckYourConnection,
                textAlign: TextAlign.center,
                style: AppTypography.bodyMd.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              PrimaryButton(
                text: sgStrings().cmRetry,
                onPressed: () => ref
                    .read(eliteStatusNotifierProvider.notifier)
                    .fetchEliteStatus(),
              ),
            ],
          ),
        ),
      );
    }

    final elite = state.eliteStatus;

    return RefreshIndicator(
      onRefresh: () => ref
          .read(eliteStatusNotifierProvider.notifier)
          .fetchEliteStatus(refresh: true),
      color: AppColors.primaryText,
      backgroundColor: AppColors.surface,
      child: ListView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.margin,
          vertical: AppSpacing.md,
        ),
        children: [
          // Hero Metallic Tier Card
          _buildHeroTierCard(elite),
          const SizedBox(height: AppSpacing.lg),

          // 3-Column Quality Metrics Card
          _buildQualityMetricsCard(elite),
          const SizedBox(height: AppSpacing.lg),

          // No perks card: none of its five perks (airport dispatch, reduced
          // commission, instant payouts, VIP line, fuel cashback) is wired to
          // any backend logic, so none is claimed here.
          const SizedBox(height: AppSpacing.md),

          // Action Button to Incentives
          PrimaryButton(
            text: sgStrings().incViewQuests,
            onPressed: () => context.push('/incentives'),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildHeroTierCard(EliteStatusModel elite) {
    final accent = elite.accentColor;
    final nextTierStr = elite.nextTier ?? 'Diamond';
    final tripsRemaining = elite.tripsToNextTier ?? 40;

    return GlassPanel(
      padding: const EdgeInsets.all(AppSpacing.lg),
      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withValues(alpha: 0.15),
                  border: Border.all(color: accent, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.3),
                      blurRadius: 16,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: Icon(
                  Icons.military_tech_rounded,
                  color: accent,
                  size: 36,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      sgStrings().txActiveStatus,
                      style: AppTypography.labelCaps.copyWith(
                        color: accent,
                        letterSpacing: 0,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      elite.tierEnum.displayName,
                      style: AppTypography.headlineSm.copyWith(
                        color: AppColors.onBackground,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${elite.totalTrips} Lifetime Completed Trips',
                      style: AppTypography.labelCaps.copyWith(
                        color: AppColors.onSurfaceVariant,
                        fontSize: SgText.sizeSmall,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),

          // Progression Bar to Next Tier
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: AppSpacing.md,
                    runSpacing: 4,
                    children: [
                      Text(
                        'Next Tier: $nextTierStr',
                        style: AppTypography.bodyMd.copyWith(
                          color: AppColors.onBackground,
                          fontWeight: FontWeight.w600,
                          fontSize: SgText.sizeSmall,
                        ),
                      ),
                      Text(
                        '$tripsRemaining more trips',
                        style: AppTypography.labelCaps.copyWith(
                          color: accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                  child: LinearProgressIndicator(
                    value: 0.65, // Generous progress representation
                    backgroundColor: AppColors.surface,
                    color: accent,
                    minHeight: 6,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQualityMetricsCard(EliteStatusModel elite) {
    return GlassPanel(
      padding: const EdgeInsets.all(AppSpacing.md),
      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.analytics_outlined,
                color: AppColors.primaryText,
                size: 20,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  sgStrings().txTierMaintenanceMetrics,
                  style: AppTypography.bodyLg.copyWith(
                    color: AppColors.onBackground,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          LayoutBuilder(
            builder: (context, box) {
              final metrics = [
                (
                  sgStrings().incRating,
                  '${elite.rating}★',
                  'Min 4.7★',
                  elite.isRatingQualified,
                ),
                (
                  sgStrings().incAcceptance,
                  elite.acceptanceRate,
                  'Min 90%',
                  elite.isAcceptanceQualified,
                ),
                (
                  sgStrings().incCancellation,
                  elite.cancellationRate,
                  'Max 4%',
                  elite.isCancellationQualified,
                ),
              ];
              // Three columns only while the longest word still fits one:
              // "QUALIFIED" and "Acceptance" broke mid-word on a phone.
              final scale = MediaQuery.textScalerOf(context).scale(100) / 100;
              final stacked = box.maxWidth / 3 < 118 * scale;
              if (stacked) {
                return Column(
                  children: [
                    for (final (i, m) in metrics.indexed) ...[
                      if (i > 0)
                        Divider(height: 20, color: AppColors.outlineVariant),
                      _buildMetricRow(m.$1, m.$2, m.$4),
                    ],
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final m in metrics)
                    Expanded(
                      child: _buildMetricCol(
                        title: m.$1,
                        value: m.$2,
                        req: m.$3,
                        isQualified: m.$4,
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _metricBadge(bool isQualified) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: (isQualified ? AppColors.success : AppColors.error).withValues(
        alpha: 0.15,
      ),
      borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        isQualified ? sgStrings().txQualified : sgStrings().txActionReq,
        maxLines: 1,
        style: AppTypography.labelCaps.copyWith(
          color: isQualified ? AppColors.success : AppColors.error,
          fontWeight: FontWeight.w600,
          fontSize: SgText.sizeSmall,
        ),
      ),
    ),
  );

  Widget _buildMetricRow(String title, String value, bool isQualified) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppTypography.labelCaps.copyWith(
                  color: AppColors.onSurfaceVariant,
                  fontSize: SgText.sizeSmall,
                ),
              ),
              Text(
                value,
                style: AppTypography.dataMono.copyWith(
                  color: AppColors.onBackground,
                  fontWeight: FontWeight.w600,
                  fontSize: SgText.sizeBody,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Flexible(child: _metricBadge(isQualified)),
      ],
    );
  }

  Widget _buildMetricCol({
    required String title,
    required String value,
    required String req,
    required bool isQualified,
  }) {
    return Column(
      children: [
        Text(
          title,
          style: AppTypography.labelCaps.copyWith(
            color: AppColors.onSurfaceVariant,
            fontSize: SgText.sizeSmall,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: AppTypography.dataMono.copyWith(
            color: AppColors.onBackground,
            fontWeight: FontWeight.w600,
            fontSize: SgText.sizeBody,
          ),
        ),
        const SizedBox(height: 4),
        _metricBadge(isQualified),
      ],
    );
  }
}
