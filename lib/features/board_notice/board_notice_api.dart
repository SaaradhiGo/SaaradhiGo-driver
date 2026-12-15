import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/dio_client.dart';

/// The Telangana Gig Workers Welfare Board data-sharing notice (14 Dec). The server owns the
/// text, the version and which language is ready; the app shows what it is sent. X-App-Version
/// goes out on every request through the shared headers interceptor.

typedef Json = Map<String, dynamic>;

class BoardNotice {
  BoardNotice.fromJson(Json j)
    : required = j['required'] == true,
      pending = j['pending'] == true,
      version = (j['version'] as String?) ?? '',
      language = (j['language'] as String?) ?? 'en',
      translationPending = j['translation_pending'] == true,
      title = (j['title'] as String?) ?? '',
      paragraphs = List<String>.from(j['paragraphs'] as List? ?? const []),
      acceptLabel = (j['accept_label'] as String?) ?? '',
      accepted = j['accepted'] is Map;

  final bool required, pending, translationPending, accepted;
  final String version, language, title, acceptLabel;
  final List<String> paragraphs;
}

/// The notice changed under the driver (409 NOTICE_VERSION_CHANGED): fetch it again.
class BoardNoticeVersionChanged implements Exception {
  const BoardNoticeVersionChanged();
}

class BoardNoticeApi {
  BoardNoticeApi(this.dio);
  final Dio dio;
  static const path = '/driver/gig-board-notice/';

  Json _data(Response<dynamic> r) {
    final body = r.data as Json;
    return (body['data'] as Json?) ?? body;
  }

  Future<BoardNotice> fetch(String lang) async => BoardNotice.fromJson(
    _data(await dio.get(path, queryParameters: {'lang': lang})),
  );

  /// Accepts the version and language the driver was shown.
  Future<BoardNotice> accept(BoardNotice n) async {
    try {
      final r = await dio.post(
        path,
        data: {'version': n.version, 'language': n.language, 'accept': true},
      );
      return BoardNotice.fromJson(_data(r));
    } on DioException catch (e) {
      final data = e.response?.data;
      final code = data is Map && data['error'] is Map
          ? (data['error'] as Map)['code']
          : null;
      if (e.response?.statusCode == 409 || code == 'NOTICE_VERSION_CHANGED') {
        throw const BoardNoticeVersionChanged();
      }
      rethrow;
    }
  }
}

final boardNoticeApiProvider = Provider<BoardNoticeApi>(
  (ref) => BoardNoticeApi(ref.watch(dioClientProvider).dio),
);

/// Whether the existing-driver prompt was already shown since the app started.
final boardNoticePromptShownProvider =
    NotifierProvider<BoardNoticePromptShown, bool>(BoardNoticePromptShown.new);

class BoardNoticePromptShown extends Notifier<bool> {
  @override
  bool build() => false;
  void mark() => state = true;
}
