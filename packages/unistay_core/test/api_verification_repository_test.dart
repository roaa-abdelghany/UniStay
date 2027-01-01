import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

void main() {
  test('uploads and submits documents only through the API', () async {
    final requests = <http.Request>[];
    final api = ApiClient(
      baseUrl: 'https://api.example.test',
      token: () async => 'firebase-token',
      client: MockClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('/documents')) {
          return http.Response(
            jsonEncode({'path': 'verification_docs/user-1/enrolment-1.png'}),
            201,
          );
        }
        return http.Response('{}', 200);
      }),
    );
    final repo = ApiVerificationRepository(api);

    final path = await repo.uploadDocument(
      userId: 'user-1',
      fileName: 'enrolment-1.png',
      bytes: [1, 2, 3],
    );
    await repo.submit(const Verification(
      userId: 'user-1',
      role: UserRole.student,
      status: VerificationStatus.pending,
      documents: ['verification_docs/user-1/enrolment-1.png'],
    ));

    expect(path, 'verification_docs/user-1/enrolment-1.png');
    expect(requests.map((request) => request.url.path), [
      '/v1/verifications/me/documents',
      '/v1/verifications/me',
    ]);
    expect(requests.first.headers['authorization'], 'Bearer firebase-token');
    expect(requests.first.headers['content-type'], startsWith('multipart/form-data;'));
    expect(jsonDecode(requests.last.body), {
      'documents': ['verification_docs/user-1/enrolment-1.png'],
    });
    api.close();
  });

  test('fetches document bytes using a short-lived signed URL without the API token', () async {
    final requests = <http.Request>[];
    final api = ApiClient(
      baseUrl: 'https://api.example.test',
      token: () async => 'firebase-token',
      client: MockClient((request) async {
        requests.add(request);
        if (request.url.host == 'api.example.test') {
          return http.Response(
            jsonEncode({'url': 'https://bucket.r2.test/signed?expires=60'}),
            200,
          );
        }
        return http.Response.bytes([137, 80, 78, 71], 200);
      }),
    );

    final bytes = await ApiVerificationRepository(api).documentBytes(
      'verification_docs/user-1/enrolment-1.png',
    );

    expect(bytes, [137, 80, 78, 71]);
    expect(requests.first.headers['authorization'], 'Bearer firebase-token');
    expect(requests.last.url.host, 'bucket.r2.test');
    expect(requests.last.headers.containsKey('authorization'), isFalse);
    api.close();
  });

  test('polls the API for the user verification and enforcement setting', () async {
    final paths = <String>[];
    final api = ApiClient(
      baseUrl: 'https://api.example.test',
      token: () async => 'firebase-token',
      client: MockClient((request) async {
        paths.add(request.url.path);
        if (request.url.path.endsWith('/enforcement')) {
          return http.Response('true', 200);
        }
        return http.Response(
          jsonEncode({
            'userId': 'user-1',
            'role': 'student',
            'status': 'pending',
            'documents': [],
            'submittedAt': 10,
          }),
          200,
        );
      }),
    );
    final repo = ApiVerificationRepository(api);

    expect((await repo.find('user-1'))?.status, VerificationStatus.pending);
    expect(await repo.isEnforced(), isTrue);
    expect(paths, ['/v1/verifications/me', '/v1/verifications/enforcement']);
    api.close();
  });
}
