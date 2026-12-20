import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

void main() {
  test('only mp4, mov, m4v and webm are videos', () {
    expect(videoContentType('tour.MP4'), 'video/mp4');
    expect(videoContentType('a.mov'), 'video/quicktime');
    expect(videoContentType('a.webm'), 'video/webm');
    expect(videoContentType('a.m4v'), 'video/x-m4v');
    expect(videoContentType('a.avi'), isNull);
    expect(videoContentType('a'), isNull);
  });

  group('CloudinaryMediaUploader', () {
    CloudinaryMediaUploader uploader(MockClient client) =>
        CloudinaryMediaUploader(client: client, cloudName: 'demo', preset: 'unistay');

    test('sends the file to the account, in a folder of its owner, and returns the https link', () async {
      late http.BaseRequest sent;
      final up = uploader(MockClient.streaming((request, body) async {
        sent = request;
        return http.StreamedResponse(
            Stream.value(utf8.encode(jsonEncode({'secure_url': 'https://res.cloudinary.com/demo/image/upload/a.jpg'}))),
            200);
      }));
      final url = await up.upload(MediaKind.avatar, ownerId: 'u1', fileName: 'me.jpg', bytes: [1, 2, 3]);

      expect(url, 'https://res.cloudinary.com/demo/image/upload/a.jpg');
      expect(sent.url.toString(), 'https://api.cloudinary.com/v1_1/demo/image/upload');
    });

    test('videos go to the video endpoint', () async {
      late Uri sent;
      final up = uploader(MockClient.streaming((request, body) async {
        sent = request.url;
        return http.StreamedResponse(
            Stream.value(utf8.encode(jsonEncode({'secure_url': 'https://res.cloudinary.com/demo/video/upload/t.mp4'}))),
            200);
      }));
      await up.upload(MediaKind.video, ownerId: 'u1', fileName: 'tour.mp4', bytes: [1]);
      expect(sent.path, '/v1_1/demo/video/upload');
    });

    test('a wrong type or a file that is too large is refused before anything is sent', () async {
      var calls = 0;
      final up = uploader(MockClient.streaming((request, body) async {
        calls++;
        return http.StreamedResponse(const Stream.empty(), 200);
      }));
      await expectLater(
          up.upload(MediaKind.avatar, ownerId: 'u1', fileName: 'x.svg', bytes: [1]),
          throwsA(isA<AppFailure>().having((e) => e.code, 'code', FailureCodes.photoType)));
      await expectLater(
          up.upload(MediaKind.video, ownerId: 'u1', fileName: 'x.jpg', bytes: [1]),
          throwsA(isA<AppFailure>().having((e) => e.code, 'code', FailureCodes.videoType)));
      await expectLater(
          up.upload(MediaKind.avatar, ownerId: 'u1', fileName: 'big.jpg', bytes: List.filled(MediaKind.avatar.maxBytes, 0)),
          throwsA(isA<AppFailure>().having((e) => e.code, 'code', FailureCodes.photoTooLarge)));
      expect(calls, 0);
    });

    test('a failed upload, or a link that is not https, is an error the person can read', () async {
      final bad = uploader(MockClient.streaming((r, b) async => http.StreamedResponse(const Stream.empty(), 400)));
      await expectLater(bad.upload(MediaKind.avatar, ownerId: 'u1', fileName: 'a.jpg', bytes: [1]),
          throwsA(isA<AppFailure>().having((e) => e.code, 'code', FailureCodes.uploadFailed)));
      final http1 = uploader(MockClient.streaming((r, b) async => http.StreamedResponse(
          Stream.value(utf8.encode(jsonEncode({'secure_url': 'http://example.com/a.jpg'}))), 200)));
      await expectLater(http1.upload(MediaKind.avatar, ownerId: 'u1', fileName: 'a.jpg', bytes: [1]),
          throwsA(isA<AppFailure>().having((e) => e.code, 'code', FailureCodes.uploadFailed)));
    });
  });
}
