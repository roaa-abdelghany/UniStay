import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:unistay_domain/unistay_domain.dart';

import 'api_client.dart';
import 'api_poll.dart';

class ApiVerificationRepository implements VerificationRepository {
  ApiVerificationRepository(
    this._api, {
    this.pollEvery = const Duration(seconds: 15),
  });

  final ApiClient _api;
  final Duration pollEvery;

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  Verification? _verification(Object? result) {
    if (result == null) return null;
    if (result is! Map || result['userId'] is! String) {
      throw const AppFailure(
        'The server returned an invalid verification record.',
        code: FailureCodes.somethingWrong,
      );
    }
    return Verification.fromMap(
      result['userId'] as String,
      Map<String, dynamic>.from(result),
    );
  }

  Future<Verification?> _find() =>
      _guard(() async => _verification(await _api.get('/v1/verifications/me')));

  @override
  Stream<Verification?> watch(String userId) =>
      pollStream(_find, pollEvery);

  @override
  Future<Verification?> find(String userId) => _find();

  @override
  Stream<bool> watchEnforced() => pollStream(isEnforced, pollEvery);

  @override
  Future<bool> isEnforced() => _guard(() async {
        final response = await _api.get('/v1/verifications/enforcement');
        if (response is! bool) {
          throw const AppFailure(
            'The server returned an invalid verification setting.',
            code: FailureCodes.somethingWrong,
          );
        }
        return response;
      });

  @override
  Future<String> uploadDocument({
    required String userId,
    required String fileName,
    required List<int> bytes,
  }) =>
      _guard(() async {
        final result = await _api.postFile(
          '/v1/verifications/me/documents',
          bytes: bytes,
          fileName: fileName,
        );
        if (result is! Map || result['path'] is! String) {
          throw const AppFailure(
            'The server returned an invalid document path.',
            code: FailureCodes.somethingWrong,
          );
        }
        final path = result['path'] as String;
        if (!Verification.isDocumentPath(path, userId)) {
          throw const AppFailure(
            'The server returned a document for a different account.',
            code: FailureCodes.somethingWrong,
          );
        }
        return path;
      });

  @override
  Future<void> submit(Verification verification) =>
      _guard(() async {
        await _api.put('/v1/verifications/me', {
          'documents': verification.documents,
        });
      });

  @override
  Future<Uint8List?> documentBytes(String path) async {
    final Object? result;
    try {
      result = await _api.get(
        '/v1/admin/verifications/document-url',
        query: {'path': path},
      );
    } on ApiException catch (e) {
      if (e.notFound) return null;
      throw e.toFailure();
    }
    if (result is! Map || result['url'] is! String) {
      throw const AppFailure(
        'The server returned an invalid document link.',
        code: FailureCodes.somethingWrong,
      );
    }
    final Uri uri;
    try {
      uri = Uri.parse(result['url'] as String);
    } on FormatException {
      throw const AppFailure(
        'The server returned an invalid document link.',
        code: FailureCodes.somethingWrong,
      );
    }
    if (uri.scheme != 'https' || uri.host.isEmpty) {
      throw const AppFailure(
        'The server returned an invalid document link.',
        code: FailureCodes.somethingWrong,
      );
    }
    try {
      final response = await _api.client.get(uri).timeout(_api.timeout);
      if (response.statusCode == 404) return null;
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw const AppFailure(
          'Could not load the verification document.',
          code: FailureCodes.somethingWrong,
        );
      }
      return response.bodyBytes;
    } on TimeoutException {
      throw const AppFailure(
        'The file storage did not answer in time.',
        code: FailureCodes.networkFailed,
      );
    } on http.ClientException catch (e) {
      throw AppFailure(e.message, code: FailureCodes.networkFailed);
    }
  }
}
