import 'package:permission_handler/permission_handler.dart' as ph;

/// What the system said to the "Allow all the time" request.
enum BackgroundGrant { granted, denied, permanentlyDenied }

/// Thin seam over `permission_handler`, so the background-location request can
/// be driven from tests.
///
/// WHY NOT `geolocator`: its `requestPermission()` only ever asks for
/// foreground location, so a driver who tapped Accept on the disclosure was
/// dropped on the app's App info page to hunt for Permissions > Location >
/// Allow all the time. `Permission.locationAlways.request()` opens the app's
/// location permission page directly on Android 11+.
abstract class BackgroundPermissionAdapter {
  Future<BackgroundGrant> request();
}

class BackgroundPermissionAdapterImpl implements BackgroundPermissionAdapter {
  const BackgroundPermissionAdapterImpl();

  @override
  Future<BackgroundGrant> request() async {
    final status = await ph.Permission.locationAlways.request();
    if (status.isGranted) return BackgroundGrant.granted;
    if (status.isPermanentlyDenied) return BackgroundGrant.permanentlyDenied;
    return BackgroundGrant.denied;
  }
}
