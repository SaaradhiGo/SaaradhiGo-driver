import 'package:dio/dio.dart';

import '../network/api_endpoints.dart';

/// Points every relative request at the API host in force NOW.
///
/// Dio fixes `baseUrl` when the client is built, but the host follows the
/// country chosen at sign-in (see MarketHosts), so it is applied per request.
class ActiveHostInterceptor extends Interceptor {
  const ActiveHostInterceptor();

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (!options.path.startsWith('http')) {
      options.baseUrl = ApiEndpoints.baseUrl;
    }
    handler.next(options);
  }
}
