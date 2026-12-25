import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/core/notifications/offer_notification.dart';

/// Round 16: the offer notification's Decline did nothing on a phone. An action
/// that opens no screen is delivered to the plugin's ActionBroadcastReceiver,
/// which the app's manifest must declare; it never did.
void main() {
  test('the manifest declares the receiver the Decline action needs', () {
    final silentActions = offerNotificationActions().where(
      (a) => !a.showsUserInterface,
    );
    expect(silentActions.map((a) => a.id), contains(offerActionDecline));

    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    expect(
      manifest,
      contains(
        'android:name="com.dexterous.flutterlocalnotifications.'
        'ActionBroadcastReceiver"',
      ),
    );
  });
}
