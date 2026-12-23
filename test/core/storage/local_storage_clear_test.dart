/// 23 Dec review: the previous driver's session keys must not reach the next.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/core/storage/local_storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('clearAll drops session keys and keeps device choices', () async {
    SharedPreferences.setMockInitialValues({
      'active_trip_id': '42',
      'pending_push_offer_v2_9': '{}',
      'offer_permissions_explained': true,
      'bg_location_explained': true,
      'is_onboarding_complete': true,
      'driver_appearance_mode_v1': 'light',
      'driver_locale_v1': 'en',
      'otp_rate_limit_timestamps': '[]',
    });
    await LocalStorageService.init();
    await LocalStorageService.clearAll();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), {
      'driver_appearance_mode_v1',
      'driver_locale_v1',
      'otp_rate_limit_timestamps',
    });
  });
}
