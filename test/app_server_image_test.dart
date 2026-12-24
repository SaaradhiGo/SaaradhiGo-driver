// 24 Dec (owner): the profile photo is a signed-in API path; the token goes
// to the API host only.
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/shared/widgets/app_server_image.dart';

const base = 'https://api.qa.example/api/v1';

void main() {
  test('a relative API path gets the API host', () {
    expect(
      resolveApiImageUrl('/api/v1/auth/users/7/avatar/?v=ab', baseUrl: base),
      'https://api.qa.example/api/v1/auth/users/7/avatar/?v=ab',
    );
    expect(
      resolveApiImageUrl('https://elsewhere.example/x.png', baseUrl: base),
      'https://elsewhere.example/x.png',
    );
  });

  test('only the API host counts as the API host', () {
    expect(
      isApiHost(
        'https://api.qa.example/api/v1/auth/users/7/avatar/',
        baseUrl: base,
      ),
      isTrue,
    );
    expect(
      isApiHost(
        'https://bucket.s3.ap-south-1.amazonaws.com/avatars/x.png',
        baseUrl: base,
      ),
      isFalse,
    );
    expect(isApiHost('http://api.qa.example/x', baseUrl: base), isFalse);
  });
}
