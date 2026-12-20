import 'dart:convert';
import 'dart:io' show File;
import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:unistay_domain/unistay_domain.dart';

import '../utils/app_config.dart';
import 'firestore_repositories.dart' show imageContentType, photoCacheControl;

/// What kind of file is stored. Each kind has its own folder, size limit and accepted types.
enum MediaKind {
  avatar('avatars', 8 * 1024 * 1024),
  video('property_videos', 50 * 1024 * 1024);

  const MediaKind(this.folder, this.maxBytes);
  final String folder;
  final int maxBytes;
}

const _videoContentTypes = {
  'mp4': 'video/mp4',
  'mov': 'video/quicktime',
  'webm': 'video/webm',
  'm4v': 'video/x-m4v',
};

/// The content type of a video file name, or null when it is not one the app accepts.
String? videoContentType(String fileName) {
  final dot = fileName.lastIndexOf('.');
  return dot < 0 ? null : _videoContentTypes[fileName.substring(dot + 1).toLowerCase()];
}

/// Stores a file and returns the link it can be read from. Two implementations exist: Firebase Storage (the default)
/// and Cloudinary, used when `CLOUDINARY_CLOUD_NAME` and `CLOUDINARY_UPLOAD_PRESET` are given. The caller has
/// already checked the size and the type; implementations check them again, since this is the last line before the
/// network.
abstract class MediaUploader {
  /// [path] is read on devices; [bytes] is used on the web (or when there is no path).
  Future<String> upload(
    MediaKind kind, {
    required String ownerId,
    required String fileName,
    List<int>? bytes,
    String? path,
  });
}

String _safe(String fileName) => fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

/// The content type for [kind], or a failure that says what is wrong.
String _contentTypeOf(MediaKind kind, String fileName) {
  final type = switch (kind) {
    MediaKind.avatar => imageContentType(fileName),
    MediaKind.video => videoContentType(fileName),
  };
  if (type != null) return type;
  throw AppFailure(
    kind == MediaKind.video ? 'Please choose an MP4, MOV or WebM video.' : 'Please choose a JPG, PNG, WebP or GIF image.',
    code: kind == MediaKind.video ? FailureCodes.videoType : FailureCodes.photoType,
  );
}

Future<Uint8List> _read(List<int>? bytes, String? path) async {
  if (bytes != null) return bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
  if (path != null && !kIsWeb) return File(path).readAsBytes();
  throw const AppFailure('The file could not be read.', code: FailureCodes.photoType);
}

void _checkSize(MediaKind kind, int length) {
  if (length >= kind.maxBytes) {
    final mb = kind.maxBytes ~/ (1024 * 1024);
    throw AppFailure(
      kind == MediaKind.video ? 'Videos must be smaller than $mb MB.' : 'Photos must be smaller than $mb MB.',
      code: kind == MediaKind.video ? FailureCodes.videoTooLarge : FailureCodes.photoTooLarge,
    );
  }
}

class FirebaseMediaUploader implements MediaUploader {
  FirebaseMediaUploader([FirebaseStorage? storage]) : _storage = storage;
  FirebaseStorage? _storage;
  FirebaseStorage get _bucket => _storage ??= FirebaseStorage.instance;

  @override
  Future<String> upload(
    MediaKind kind, {
    required String ownerId,
    required String fileName,
    List<int>? bytes,
    String? path,
  }) async {
    final contentType = _contentTypeOf(kind, fileName);
    final data = await _read(bytes, path);
    _checkSize(kind, data.length);
    // Every upload has a name of its own, so a file never changes under its address.
    final ref = _bucket.ref('${kind.folder}/$ownerId/${DateTime.now().millisecondsSinceEpoch}_${_safe(fileName)}');
    await ref.putData(data, SettableMetadata(contentType: contentType, cacheControl: photoCacheControl));
    return ref.getDownloadURL();
  }
}

/// Uploads to Cloudinary with an *unsigned* preset. The preset must restrict the folder, the formats and the size on
/// Cloudinary's side: anyone who has the app can send to it. Signed uploads need our own server (phase 4).
class CloudinaryMediaUploader implements MediaUploader {
  CloudinaryMediaUploader({http.Client? client, String? cloudName, String? preset})
      : _client = client ?? http.Client(),
        _cloud = cloudName ?? cloudinaryCloudName,
        _preset = preset ?? cloudinaryUploadPreset;

  final http.Client _client;
  final String _cloud;
  final String _preset;

  @override
  Future<String> upload(
    MediaKind kind, {
    required String ownerId,
    required String fileName,
    List<int>? bytes,
    String? path,
  }) async {
    _contentTypeOf(kind, fileName);
    final data = await _read(bytes, path);
    _checkSize(kind, data.length);
    final resource = kind == MediaKind.video ? 'video' : 'image';
    final request = http.MultipartRequest('POST', Uri.parse('https://api.cloudinary.com/v1_1/$_cloud/$resource/upload'))
      ..fields['upload_preset'] = _preset
      ..fields['folder'] = '${kind.folder}/$ownerId'
      ..files.add(http.MultipartFile.fromBytes('file', data, filename: _safe(fileName)));
    final res = await http.Response.fromStream(await _client.send(request).timeout(const Duration(minutes: 3)));
    final body = res.statusCode == 200 ? jsonDecode(res.body) : null;
    final url = body is Map ? body['secure_url'] : null;
    if (url is! String || !url.startsWith('https://')) {
      throw const AppFailure('The upload failed. Please try again.', code: FailureCodes.uploadFailed);
    }
    return url;
  }
}

/// The uploader the build is set up for.
MediaUploader defaultMediaUploader() => useCloudinary ? CloudinaryMediaUploader() : FirebaseMediaUploader();
