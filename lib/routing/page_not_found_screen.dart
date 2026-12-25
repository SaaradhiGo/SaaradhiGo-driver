import 'package:saaradhigo_driver/ui/sg_l10n.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_spacing.dart';
import '../../shared/widgets/buttons.dart';
import 'app_router.dart';
import 'package:saaradhigo_driver/ui/sg_tokens.dart';

class PageNotFoundScreen extends StatelessWidget {
  final String? errorMessage;

  const PageNotFoundScreen({super.key, this.errorMessage});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(sgStrings().pnfTitle)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.margin),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.error_outline,
                size: 64,
                color: SgColors.danger,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                errorMessage ?? sgStrings().txThePageYouAre,
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.lg),
              PrimaryButton(
                text: sgStrings().pnfHome,
                onPressed: () {
                  context.goNamed(AppRoute.home.name);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
