// The API's record of the signed-in person, and reports of each kind going where their subject lives.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

import 'fakes.dart';

http.Response _ok(Object body, [int s = 200]) => http.Response(jsonEncode(body), s, headers: {'content-type': 'application/json'});

void main() {
  late List<http.Request> seen;
  late http.Response Function(http.Request) answer;
  late ApiClient api;

  setUp(() {
    seen = [];
    answer = (_) => _ok([]);
    api = ApiClient(baseUrl: 'https://a.test', token: () async => 't', client: MockClient((r) async {
      seen.add(r);
      return answer(r);
    }));
  });

  String line(http.Request r) => '${r.method} ${r.url.path}';

  group('ApiAccount', () {
    ApiProfile? profile = (uid: 'u1', name: 'Sara', role: 'student', phone: '', avatarUrl: null);

    test('says who is signed in once, before the first request, and again after a change', () async {
      final account = ApiAccount(api, () async => profile);
      await Future.wait([api.get('/v1/bookings'), api.get('/v1/threads')]);
      await api.get('/v1/bookings');
      expect(seen.where((r) => r.url.path == '/v1/me').length, 1);
      expect(line(seen.first), 'PUT /v1/me');
      expect(jsonDecode(seen.first.body), {'name': 'Sara', 'role': 'student', 'phone': ''});
      account.changed();
      await api.get('/v1/bookings');
      expect(seen.where((r) => r.url.path == '/v1/me').length, 2);
    });

    test('a refused or missing profile does not stop the request', () async {
      ApiAccount(api, () async => null);
      await api.get('/v1/bookings');
      expect(seen.map(line), ['GET /v1/bookings']);
    });

    test('erasing uses the token taken before the sign-in was removed', () async {
      var token = 'before';
      final client = ApiClient(baseUrl: 'https://a.test', token: () async => token, client: MockClient((r) async {
        seen.add(r);
        return _ok({'status': 'deleted'});
      }));
      final after = await ApiAccount(client, () async => null).prepareErase();
      token = '';
      await after();
      expect(line(seen.single), 'DELETE /v1/me');
      expect(seen.single.headers['authorization'], 'Bearer before');
    });
  });

  group('ApiReportRepository', () {
    ApiReportRepository repo({bool all = true}) => ApiReportRepository(api, FakeReportRepository(),
        messages: all, reviews: all, bookings: all, listings: all, pollEvery: const Duration(milliseconds: 30));

    test('each kind is filed where its subject lives', () async {
      answer = (_) => _ok({'id': 'x'}, 201);
      final r = repo();
      await r.submit(const Report(id: '', propertyId: 'p1', propertyTitle: '', landlordId: '', reporterId: 'u1', reason: 'fake', status: 'open', createdAt: 1));
      await r.submitReview(const ReviewReport(id: '', reviewId: 'p1__u2', propertyId: 'p1', authorId: 'u2', reporterId: 'u1', text: '', reason: 'false', status: 'open', createdAt: 1));
      await r.submitBooking(const BookingReport(id: '', bookingId: 'b1', propertyId: 'p1', propertyTitle: '', studentId: 's', landlordId: 'l', reporterId: 'u1', text: '', reason: 'spam', status: 'open', createdAt: 1));
      expect(seen.map(line), ['POST /v1/listings/p1/report', 'POST /v1/reviews/p1__u2/report', 'POST /v1/bookings/b1/report']);
    });

    test('an area that is off keeps its reports in Firestore', () async {
      final r = repo(all: false);
      await r.submit(const Report(id: '', propertyId: 'p1', propertyTitle: '', landlordId: '', reporterId: 'u1', reason: 'fake', status: 'open', createdAt: 1));
      expect(seen, isEmpty);
    });

    test('the administrator reads and closes each kind', () async {
      answer = (_) => _ok([]);
      final r = repo();
      await r.watchOpenReviews().first;
      await r.watchClosedBookings().first;
      await r.watchOpen().first;
      await r.watchOpenMessages().first;
      await r.watchOpenBookings().first;
      expect(seen.map((x) => x.url.path), [
        '/v1/admin/review-reports',
        '/v1/admin/booking-reports',
        '/v1/admin/reports',
        '/v1/admin/message-reports',
        '/v1/admin/booking-reports',
      ]);
      seen.clear();
      await r.dismissMessage('message-1__u1');
      await r.resolveReview('review-1__u1');
      await r.dismissBooking('booking-1__u1');
      await r.resolveBooking('booking-2__u1');
      await r.resolve('p1__u1');
      expect(seen.map(line), [
        'PATCH /v1/admin/message-reports/message-1__u1',
        'PATCH /v1/admin/review-reports/review-1__u1',
        'PATCH /v1/admin/booking-reports/booking-1__u1',
        'PATCH /v1/admin/booking-reports/booking-2__u1',
        'POST /v1/admin/reports/p1__u1',
      ]);
      expect(seen.map((r) => jsonDecode(r.body)['status']), [
        'dismissed',
        'resolved',
        'dismissed',
        'resolved',
        'resolved',
      ]);
    });
  });
}
