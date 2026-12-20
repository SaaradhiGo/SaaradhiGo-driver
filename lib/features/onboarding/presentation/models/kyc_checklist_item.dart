import 'package:saaradhigo_driver/ui/sg_l10n.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/validation/full_name.dart';
import '../../../../domain/models/driver_profile_model.dart';

enum KycItemStatus {
  verified,
  reviewing,
  actionRequired,
  notUploaded;

  String get label {
    switch (this) {
      case KycItemStatus.verified:
        return 'Received';
      case KycItemStatus.reviewing:
        return 'Reviewing';
      case KycItemStatus.actionRequired:
        return sgStrings().txActionNeeded;
      case KycItemStatus.notUploaded:
        return sgStrings().txNotUploaded2;
    }
  }

  Color get color {
    switch (this) {
      case KycItemStatus.verified:
        return AppColors.primaryText;
      case KycItemStatus.reviewing:
        return AppColors.primaryText;
      case KycItemStatus.actionRequired:
        return AppColors.error;
      case KycItemStatus.notUploaded:
        return AppColors.onSurfaceVariant;
    }
  }

  IconData get icon {
    switch (this) {
      case KycItemStatus.verified:
        return Icons.check_circle;
      case KycItemStatus.reviewing:
        return Icons.sync;
      case KycItemStatus.actionRequired:
        return Icons.error_outline;
      case KycItemStatus.notUploaded:
        return Icons.radio_button_unchecked;
    }
  }
}

class KycChecklistItem {
  const KycChecklistItem({
    required this.id,
    required this.title,
    required this.icon,
    required this.status,
    required this.targetRoute,
    this.rejectionReason,
  });

  final String id;
  final String title;
  final IconData icon;
  final KycItemStatus status;
  final String targetRoute;
  final String? rejectionReason;

  bool get isActionRequired =>
      status == KycItemStatus.actionRequired ||
      status == KycItemStatus.notUploaded;

  /// Builds the 4 dynamic KYC items by inspecting the driver profile.
  static List<KycChecklistItem> fromProfile(DriverProfileModel profile) {
    final isGlobalApproved = profile.approved;
    final isGlobalRejected =
        (profile.kycStatus ?? '').toLowerCase() == 'rejected';

    // 1. Personal Identity & Photo
    final hasUserPhoto =
        profile.user?.avatar != null && profile.user!.avatar!.isNotEmpty;
    final hasUserDetails =
        (profile.user?.isUpdated ?? false) ||
        (profile.user?.fullName != null && profile.user!.fullName!.isNotEmpty);
    // A driver whose profile shows no usable name is asked for it on this step.
    // Only when the profile actually carries the user (the backend can omit it)
    // and the driver is not already approved: a named driver, or one we cannot
    // see the name of, is never re-prompted.
    final nameMissing =
        !isGlobalApproved &&
        profile.user != null &&
        !hasUsableName(profile.user!.fullName);
    final identityStatus = nameMissing
        ? KycItemStatus.actionRequired
        : isGlobalApproved
        ? KycItemStatus.verified
        : (isGlobalRejected && !hasUserPhoto
              ? KycItemStatus.actionRequired
              : ((hasUserPhoto || hasUserDetails)
                    ? KycItemStatus.verified
                    : KycItemStatus.notUploaded));

    // 2. Driving Licence
    final hasLicenceDoc =
        profile.licenseDoc != null && profile.licenseDoc!.isNotEmpty;
    final isLicenceExpired =
        profile.licenseExpiry != null &&
        profile.licenseExpiry!.isBefore(DateTime.now());
    final licenceStatus = isGlobalApproved
        ? KycItemStatus.verified
        : (isLicenceExpired
              ? KycItemStatus.actionRequired
              : (hasLicenceDoc
                    ? (isGlobalRejected
                          ? KycItemStatus.actionRequired
                          : KycItemStatus.verified)
                    : KycItemStatus.notUploaded));
    final licenceRejection = isLicenceExpired
        ? sgStrings().txLicenceHasExpiredPlease
        : (isGlobalRejected && licenceStatus == KycItemStatus.actionRequired
              ? sgStrings().txLicenceDocumentWasDeclined
              : null);

    // 3. Vehicle Registration & RC
    final hasActiveVehicle =
        profile.activeVehicle != null ||
        (profile.activeVehicleDetails != null &&
            profile.activeVehicleDetails!.isNotEmpty);
    final vehicleStatus = isGlobalApproved
        ? KycItemStatus.verified
        : (hasActiveVehicle
              ? KycItemStatus.verified
              : (isGlobalRejected
                    ? KycItemStatus.actionRequired
                    : KycItemStatus.notUploaded));
    final vehicleRejection =
        (isGlobalRejected && vehicleStatus == KycItemStatus.actionRequired)
        ? sgStrings().txVehicleRegistrationDetailsRequire
        : null;

    // 4. Bank Account & Payouts
    final hasBankDetails = profile.user?.isUpdated ?? false || hasActiveVehicle;
    final bankStatus = isGlobalApproved
        ? KycItemStatus.verified
        : (hasBankDetails
              ? KycItemStatus.reviewing
              : KycItemStatus.notUploaded);

    return [
      KycChecklistItem(
        id: 'identity',
        title: sgStrings().kycIdentity,
        icon: Icons.badge,
        status: identityStatus,
        targetRoute: '/onboarding/personal',
        rejectionReason: nameMissing
            ? sgStrings().txPleaseAddYourFull
            : (isGlobalRejected &&
                  identityStatus == KycItemStatus.actionRequired)
            ? sgStrings().txProfilePhotoUnclearOr
            : null,
      ),
      KycChecklistItem(
        id: 'licence',
        title: sgStrings().kycLicence,
        icon: Icons.credit_card,
        status: licenceStatus,
        targetRoute: '/onboarding/licence',
        rejectionReason: licenceRejection,
      ),
      KycChecklistItem(
        id: 'vehicle',
        title: sgStrings().kycVehicle,
        icon: Icons.directions_car,
        status: vehicleStatus,
        targetRoute: '/onboarding/vehicle',
        rejectionReason: vehicleRejection,
      ),
      KycChecklistItem(
        id: 'bank',
        title: sgStrings().kycBank,
        icon: Icons.account_balance,
        status: bankStatus,
        targetRoute: '/onboarding/photo-bank',
      ),
    ];
  }
}
