import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/network/environment_config.dart';
import '../../core/storage/secure_storage_service.dart';
import '../../core/theme/app_colors.dart';

/// Displays an image URL returned by the API (avatar, rc_doc, license_doc).
///
/// Since 24 Dec 2026 (owner) a profile photo comes back as a signed-in API
/// path (`/api/v1/auth/users/<id>/avatar/?v=...`), never a storage link: a
/// relative path gets the API host, and a URL on the API host is loaded with
/// the session's bearer token. The token never goes to any other host.
/// Document view links still carry their own five-minute ticket.
class AppServerImage extends StatelessWidget {
  const AppServerImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.errorWidget,
  });

  final String url;
  final BoxFit fit;
  final PlaceholderWidgetBuilder? placeholder;
  final LoadingErrorWidgetBuilder? errorWidget;

  @override
  Widget build(BuildContext context) {
    final resolved = resolveApiImageUrl(url);
    if (!isApiHost(resolved)) return _image(context, resolved, null);
    return FutureBuilder<String?>(
      future: SecureStorageService.getAccessToken(),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return (placeholder ?? _defaultPlaceholder)(context, resolved);
        }
        final token = snap.data;
        return _image(
          context,
          resolved,
          token == null || token.isEmpty
              ? null
              : {'Authorization': 'Bearer $token'},
        );
      },
    );
  }

  Widget _image(
    BuildContext context,
    String resolved,
    Map<String, String>? headers,
  ) {
    return CachedNetworkImage(
      imageUrl: resolved,
      httpHeaders: headers,
      fit: fit,
      placeholder: placeholder ?? _defaultPlaceholder,
      errorWidget:
          errorWidget ??
          (context, url, error) => ColoredBox(
            color: AppColors.surfaceContainerHigh,
            child: Icon(
              Icons.broken_image_outlined,
              color: AppColors.onSurfaceVariant,
            ),
          ),
    );
  }

  static Widget _defaultPlaceholder(BuildContext context, String url) =>
      ColoredBox(
        color: AppColors.surfaceContainerHigh,
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
}

/// [raw] with the API host when it is a relative path; otherwise as it is.
String resolveApiImageUrl(String raw, {String? baseUrl}) {
  final value = raw.trim();
  if (!value.startsWith('/')) return value;
  final base = Uri.tryParse(baseUrl ?? EnvironmentConfig.apiBaseUrl);
  if (base == null || !base.hasScheme || base.host.isEmpty) return value;
  return '${base.origin}$value';
}

/// Whether [url] is on the API host (same scheme, host and port).
bool isApiHost(String url, {String? baseUrl}) {
  final target = Uri.tryParse(url);
  final base = Uri.tryParse(baseUrl ?? EnvironmentConfig.apiBaseUrl);
  if (target == null || base == null || base.host.isEmpty) return false;
  return target.scheme == base.scheme &&
      target.host == base.host &&
      target.port == base.port;
}
