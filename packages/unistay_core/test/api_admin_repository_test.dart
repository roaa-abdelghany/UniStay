import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

class _AdminFallback implements AdminRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('admin access is checked through the API using the current Firebase token', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/v1/me');
      expect(request.method, 'GET');
      expect(request.headers['authorization'], 'Bearer firebase-id-token');
      return http.Response(jsonEncode({'id': 'admin-1', 'admin': true}), 200);
    });
    final api = ApiClient(
      baseUrl: 'https://api.example.test',
      token: () async => 'firebase-id-token',
      client: client,
    );
    final admin = ApiAdminRepository(api, fallback: _AdminFallback());

    expect(await admin.isAdmin('admin-1'), isTrue);
    api.close();
  });
}
