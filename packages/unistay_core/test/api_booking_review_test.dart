// Requests and reviews served by the UniStay API: what is asked, what is read back, how the lists are cut.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

import 'fakes.dart';

Map<String, dynamic> _b(String id, {String student = 's1', String landlord = 'l1', String status = 'Pending', String date = '2026-12-25', String property = 'p1', int at = 1}) => {
      'id': id, 'propertyId': property, 'propertyTitle': 'Room', 'propertyPhoto': '', 'propertyRent': 3000, 'studentId': student, 'studentName': 'Sara',
      'studentPhone': '', 'landlordId': landlord, 'kind': 'visit', 'date': date, 'timeSlot': '10:00 AM', 'roomOption': '', 'notes': '', 'status': status,
      'createdAt': at, 'studentVerified': true, 'updatedBy': student,
    };

Map<String, dynamic> _r(String uid, {int rating = 5, int at = 1}) => {
      'id': 'p1__$uid', 'propertyId': 'p1', 'userId': uid, 'userName': 'Sara', 'rating': rating, 'comment': 'Nice',
      'categories': {'security': 5, 'cleanliness': 5, 'electricity': 5, 'water': 5, 'landlord': 5, 'value': 5}, 'createdAt': at, 'verifiedStudent': true,
    };

http.Response _ok(Object body, [int s = 200]) => http.Response(jsonEncode(body), s, headers: {'content-type': 'application/json'});
http.Response _err(int s, String code, String m) => _ok({'error': {'code': code, 'message': m}}, s);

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

  group('ApiBookingRepository', () {
    late ApiBookingRepository repo;
    setUp(() => repo = ApiBookingRepository(api, FakeBookingRepository(), pollEvery: const Duration(milliseconds: 30)));

    test('the student\'s list is theirs only, newest first, cut to the limit', () async {
      answer = (_) => _ok([_b('a', at: 1), _b('b', at: 3), _b('c', at: 2), _b('x', student: 'other', at: 9)]);
      final list = await repo.watchForStudent('s1', limit: 2).first;
      expect(list.map((b) => b.id), ['b', 'c']);
      expect(seen.single.url.path, '/v1/bookings');
      expect(seen.single.headers['authorization'], 'Bearer t');
    });

    test('the landlord\'s lists: all, pending, and accepted ahead soonest first', () async {
      answer = (_) => _ok([
            _b('a', status: 'Pending', at: 1), _b('b', status: 'Accepted', date: '2026-12-30'), _b('c', status: 'Accepted', date: '2026-12-22'),
            _b('old', status: 'Accepted', date: '2026-11-01'), _b('z', landlord: 'other'),
          ]);
      expect((await repo.watchForLandlord('l1', limit: 10).first).length, 4);
      expect((await repo.watchPendingForLandlord('l1', limit: 10).first).map((b) => b.id), ['a']);
      expect((await repo.watchAcceptedAheadForLandlord('l1', fromDay: '2026-12-20', limit: 10).first).map((b) => b.id), ['c', 'b']);
    });

    test('allForLandlord can be for one listing; pendingBetween finds the open ones of a pair', () async {
      answer = (_) => _ok([_b('a'), _b('b', property: 'p2'), _b('c', status: 'Accepted')]);
      expect((await repo.allForLandlord('l1')).length, 3);
      expect((await repo.allForLandlord('l1', propertyId: 'p2')).map((b) => b.id), ['b']);
      expect((await repo.pendingBetween('s1', 'l1')).map((b) => b.id), ['a', 'b']);
    });

    test('create posts only what the student chooses and returns the id', () async {
      answer = (_) => _ok({'id': 'new1'}, 201);
      final id = await repo.create(Booking.fromMap('', {..._b('x'), 'kind': 'booking', 'timeSlot': 'Move-in', 'durationMonths': 6, 'notes': 'hi'}));
      expect(id, 'new1');
      final body = jsonDecode(seen.single.body) as Map;
      expect(body, {'propertyId': 'p1', 'kind': 'booking', 'date': '2026-12-25', 'timeSlot': 'Move-in', 'durationMonths': 6, 'roomOption': '', 'notes': 'hi'});
    });

    test('a refusal becomes the failure the screen shows', () async {
      answer = (_) => _err(409, 'already-exists', 'You already asked for this day and time.');
      await expectLater(repo.create(Booking.fromMap('', _b('x'))), throwsA(isA<AppFailure>().having((f) => f.code, 'code', 'already-exists')));
    });

    test('one request: found, or null when it is gone', () async {
      answer = (_) => _ok(_b('a'));
      expect((await repo.watchById('a').first)!.id, 'a');
      expect(seen.single.url.path, '/v1/bookings/a');
      answer = (_) => _err(404, 'not-found', 'No such request.');
      expect(await repo.watchById('a').first, isNull);
    });

    test('status changes: accept, reject with reason, cancel, and a move', () async {
      answer = (_) => _ok({'id': 'a'});
      await repo.updateStatus('a', BookingStatus.accepted, updatedBy: 'l1', date: '2026-12-26', timeSlot: '11:00 AM');
      expect(jsonDecode(seen.last.body), {'status': 'Accepted'});
      expect(seen.last.method, 'PATCH');
      await repo.updateStatus('a', BookingStatus.rejected, updatedBy: 'l1', rejectReason: 'full', rejectNote: '  next month ');
      expect(jsonDecode(seen.last.body), {'status': 'Rejected', 'rejectReason': 'full', 'rejectNote': 'next month'});
      await repo.updateStatus('a', BookingStatus.cancelled, updatedBy: 's1', rejectReason: 'full');
      expect(jsonDecode(seen.last.body), {'status': 'Cancelled'});
      await repo.updateStatus('a', BookingStatus.pending, updatedBy: 's1', date: '2026-12-28', timeSlot: '03:00 PM');
      expect(jsonDecode(seen.last.body), {'date': '2026-12-28', 'timeSlot': '03:00 PM'});
    });
  });

  group('ApiReviewRepository', () {
    late ApiReviewRepository repo;
    setUp(() => repo = ApiReviewRepository(api, FakeReviewRepository(), pollEvery: const Duration(milliseconds: 30)));

    test('reviews of a listing, newest first, and the star counts', () async {
      answer = (_) => _ok([_r('a', rating: 5, at: 1), _r('b', rating: 3, at: 5), _r('c', rating: 5, at: 3)]);
      expect((await repo.watchForProperty('p1', limit: 2).first).map((r) => r.userId), ['b', 'c']);
      expect(seen.first.url.path, '/v1/listings/p1/reviews');
      expect(await repo.starCounts('p1'), {1: 0, 2: 0, 3: 1, 4: 0, 5: 2});
    });

    test('several listings at once, and find by id', () async {
      answer = (r) => _ok([_r('a')]);
      expect((await repo.allForProperties(['p1', 'p1'])).length, 2);
      expect((await repo.find('p1__a'))!.userId, 'a');
      expect(await repo.find('p1__zzz'), isNull);
      expect(await repo.find('nonsense'), isNull);
    });

    test('canReview asks the API; add posts the stars and the comment; delete says whether anything was removed', () async {
      answer = (_) => _ok({'canReview': true});
      expect(await repo.canReview('p1', 'me'), isTrue);
      expect(seen.last.url.path, '/v1/listings/p1/can-review');
      answer = (_) => _ok({'id': 'p1__me'}, 201);
      await repo.add(Review.fromMap('p1__me', _r('me')));
      final body = jsonDecode(seen.last.body) as Map;
      expect(body.keys.toSet(), {'rating', 'categories', 'comment'});
      expect(seen.last.url.path, '/v1/listings/p1/reviews');
      answer = (_) => _ok({'status': 'deleted'});
      expect(await repo.delete(Review.fromMap('p1__me', _r('me'))), isTrue);
      expect(seen.last.method, 'DELETE');
      expect(seen.last.url.path, '/v1/listings/p1/reviews/me');
      answer = (_) => _err(404, 'not-found', 'gone');
      expect(await repo.delete(Review.fromMap('p1__me', _r('me'))), isFalse);
    });
  });

  test('the areas are switched one by one', () {
    final c = ApiConfig.parse('https://a.test', 'bookings, reviews');
    expect(c.uses(ApiConfig.bookings), isTrue);
    expect(c.uses(ApiConfig.reviews), isTrue);
    expect(c.uses(ApiConfig.listings), isFalse);
  });
}
