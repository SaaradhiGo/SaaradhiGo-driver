import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/routing/app_router.dart';

void main() {
  test('an approved driver can open the Board notice and a setup step', () {
    expect(isOnboardingPageForApprovedDriver('/onboarding/board-notice'), true);
    expect(isOnboardingPageForApprovedDriver('/onboarding/step/payouts'), true);
  });

  test('the rest of onboarding still sends an approved driver Home', () {
    expect(isOnboardingPageForApprovedDriver('/onboarding/ready'), false);
    expect(isOnboardingPageForApprovedDriver('/onboarding/personal'), false);
  });
}
