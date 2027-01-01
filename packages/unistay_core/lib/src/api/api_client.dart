import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:unistay_domain/unistay_domain.dart';

/// An answer of the UniStay API that was not a success.
class ApiException implements Exception {
  const ApiException(this.status, this.message, {this.code});

  /// The HTTP status; 0 when the server could not be reached at all.
  final int status;
  final String message;

  /// The same words the Cloud Functions use (`not-found`, `permission-denied`, ...), when the API gave one.
  final String? code;

  bool get isNetwork => status == 0;
  bool get notFound => status == 404;

  /// The failure the screens already know how to show.
  AppFailure toFailure() => AppFailure(message, code: isNetwork ? FailureCodes.networkFailed : code);

  @override
  String toString() => 'ApiException($status${code == null ? '' : ' $code'}): $message';
}

/// A small JSON client for the UniStay API. [token] gives the caller's Firebase sign-in token (or null when signed out).
class ApiClient {
  ApiClient({
    required String baseUrl,
    required this.token,
    http.Client? client,
    this.timeout = const Duration(seconds: 15),
  })  : baseUrl = baseUrl.replaceFirst(RegExp(r'/+$'), ''),
        _http = client ?? http.Client();

  final String baseUrl;
  final Future<String?> Function() token;
  final Duration timeout;
  final http.Client _http;

  http.Client get client => _http;

  /// Run before every signed-in request except those about the account itself (see [ApiAccount.ensure]).
  Future<void> Function()? beforeRequest;

  Future<Object?> get(String path, {Map<String, String>? query}) => _send('GET', path, query: query);
  Future<Object?> post(String path, [Object? body]) => _send('POST', path, body: body ?? const {});
  Future<Object?> patch(String path, Object body) => _send('PATCH', path, body: body);
  Future<Object?> put(String path, [Object? body]) => _send('PUT', path, body: body);
  Future<Object?> delete(String path) => _send('DELETE', path);

  Future<Object?> postFile(
    String path, {
    required List<int> bytes,
    required String fileName,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final request = http.MultipartRequest('POST', uri);
    if (beforeRequest != null && path != '/v1/me') await beforeRequest!();
    final t = await token();
    request.headers['accept'] = 'application/json';
    if (t != null && t.isNotEmpty) request.headers['authorization'] = 'Bearer $t';
    request.files.add(http.MultipartFile.fromBytes('file', bytes, filename: fileName));
    return _sendRequest(request);
  }

  Future<Object?> _send(String method, String path, {Map<String, String>? query, Object? body}) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: (query == null || query.isEmpty) ? null : query);
    final request = http.Request(method, uri);
    if (beforeRequest != null && path != '/v1/me') await beforeRequest!();
    final t = await token();
    request.headers['accept'] = 'application/json';
    if (t != null && t.isNotEmpty) request.headers['authorization'] = 'Bearer $t';
    if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    return _sendRequest(request);
  }

  Future<Object?> _sendRequest(http.BaseRequest request) async {
    final http.Response res;
    try {
      res = await http.Response.fromStream(await _http.send(request).timeout(timeout)).timeout(timeout);
    } on TimeoutException {
      throw const ApiException(0, 'The server did not answer in time.');
    } on http.ClientException catch (e) {
      throw ApiException(0, e.message);
    } on Exception catch (e) {
      // A socket error on mobile; web gives a ClientException above.
      throw ApiException(0, '$e');
    }
    Object? decoded;
    if (res.body.isNotEmpty) {
      try {
        decoded = jsonDecode(utf8.decode(res.bodyBytes));
      } on FormatException {
        decoded = null;
      }
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return decoded;
    String? code;
    var message = 'Something went wrong (${res.statusCode}).';
    if (decoded is Map) {
      final err = decoded['error'];
      if (err is Map) {
        code = err['code'] as String?;
        message = (err['message'] as String?) ?? message;
      } else if (decoded['message'] is String) {
        message = decoded['message'] as String;
      }
    }
    throw ApiException(res.statusCode, message, code: code);
  }

  void close() => _http.close();
}
