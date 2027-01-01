import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

void main() {
  test('overview stats are loaded and validated through the admin API',
      () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      expect(request.url.path, '/v1/admin/stats');
      expect(request.method, 'GET');
      expect(request.headers['authorization'], 'Bearer firebase-id-token');
      return http.Response(
        jsonEncode({
          'users': {
            'student': 12,
            'landlord': 7,
            'admin': 2,
            'suspended': 3,
          },
          'listings': {
            'total': 9,
            'hidden': 1,
            'paused': 2,
            'featured': 4,
          },
          'bookings': {'Pending': 5, 'Accepted': 3},
          'openReports': 6,
          'openTickets': 7,
          'answeredTickets': 8,
        }),
        200,
      );
    });
    final api = ApiClient(
      baseUrl: 'https://api.example.test',
      token: () async => 'firebase-id-token',
      client: client,
    );
    final admin = ApiAdminRepository(api);

    final stats = await admin.overviewStats();

    expect(stats.users, 21);
    expect(stats.listings, 9);
    expect(stats.bookings, 8);
    expect(stats.bookingsByStatus, {
      BookingStatus.pending: 5,
      BookingStatus.accepted: 3,
    });
    expect(stats.openReports, 6);
    expect(stats.openTickets, 7);
    expect(stats.answeredTickets, 8);
    expect(requests, hasLength(1));
    api.close();
  });

  test('overview stats reject unsupported booking statuses', () async {
    final client = MockClient((request) async => http.Response(
          jsonEncode({
            'users': {'student': 0, 'landlord': 0, 'admin': 0, 'suspended': 0},
            'listings': {'total': 0, 'hidden': 0, 'paused': 0, 'featured': 0},
            'bookings': {'Scheduled': 1},
            'openReports': 0,
            'openTickets': 0,
            'answeredTickets': 0,
          }),
          200,
        ));
    final api = ApiClient(
      baseUrl: 'https://api.example.test',
      token: () async => 'firebase-id-token',
      client: client,
    );

    await expectLater(
      ApiAdminRepository(api).overviewStats(),
      throwsA(isA<AppFailure>()),
    );
    api.close();
  });

  test(
      'admin access is checked through the API using the current Firebase token',
      () async {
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
    final admin = ApiAdminRepository(api);

    expect(await admin.isAdmin('admin-1'), isTrue);
    api.close();
  });

  test('user moderation searches and reads details through API routes only',
      () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.url.path == '/v1/admin/users') {
        expect(request.url.queryParameters, {'limit': '12', 'q': 'sara'});
        return http.Response(
            jsonEncode([
              {
                'id': 'user-1',
                'name': 'Sara Ali',
                'email': 'sara@example.test',
                'role': 'student',
                'suspended': true,
                'suspensionReason': 'Repeated spam',
                'suspensionAdminId': 'admin-1',
                'suspendedAt': 1700000000000
              },
            ]),
            200);
      }
      if (request.url.path == '/v1/admin/users/user-1') {
        return http.Response(
            jsonEncode({
              'id': 'user-1',
              'name': 'Sara Ali',
              'email': 'sara@example.test',
              'role': 'student',
              'suspended': false,
            }),
            200);
      }
      if (request.url.path == '/v1/admin/users/missing') {
        return http.Response(
            jsonEncode({
              'error': {'code': 'not-found', 'message': 'No such person.'}
            }),
            404);
      }
      throw StateError('Unexpected request ${request.method} ${request.url}');
    });
    final api = ApiClient(
      baseUrl: 'https://api.example.test',
      token: () async => 'firebase-id-token',
      client: client,
    );
    final admin = ApiAdminRepository(api);

    final users = await admin.users(limit: 12, query: '  sara ');
    expect(users.single.profile.id, 'user-1');
    expect(users.single.suspension?.reason, 'Repeated spam');
    expect((await admin.user('user-1'))?.profile.name, 'Sara Ali');
    expect(await admin.user('missing'), isNull);
    expect(requests, hasLength(3));
    api.close();
  });

  test('verification moderation, warnings, counts and enforcement use admin API routes', () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.url.path == '/v1/admin/verifications') {
        return http.Response(jsonEncode([
          {
            'userId': 'user-1',
            'role': 'student',
            'status': 'pending',
            'fullName': 'Sara Ali',
            'documents': ['verification_docs/user-1/enrolment-1.png'],
            'submittedAt': 10,
          }
        ]), 200);
      }
      if (request.url.path == '/v1/admin/verifications/counts') {
        return http.Response(jsonEncode({'pending': 1, 'approved': 0}), 200);
      }
      if (request.url.path == '/v1/admin/verifications/user-1/flags') {
        return http.Response(jsonEncode({
          'userId': 'user-1',
          'samePhone': ['user-2'],
          'sameDocument': [],
        }), 200);
      }
      return http.Response('{}', 200);
    });
    final api = ApiClient(
      baseUrl: 'https://api.example.test',
      token: () async => 'firebase-id-token',
      client: client,
    );
    final admin = ApiAdminRepository(api);

    final queue = await admin.watchVerifications(
      status: VerificationStatus.pending,
    ).first;
    final counts = await admin.verificationCounts();
    final flags = await admin.watchVerificationFlags('user-1').first;
    await admin.setVerification(
      Verification(
        userId: queue.single.userId,
        role: queue.single.role,
        status: VerificationStatus.approved,
        fullName: queue.single.fullName,
        documents: queue.single.documents,
        submittedAt: queue.single.submittedAt,
      ),
      adminId: 'admin-1',
    );
    await admin.setVerificationEnforced(true, adminId: 'admin-1');

    expect(queue.single.userId, 'user-1');
    expect(counts[VerificationStatus.pending], 1);
    expect(flags?.samePhone, ['user-2']);
    expect(requests.map((request) => request.url.path), [
      '/v1/admin/verifications',
      '/v1/admin/verifications/counts',
      '/v1/admin/verifications/user-1/flags',
      '/v1/admin/verifications/user-1/decision',
      '/v1/admin/verifications/enforcement',
    ]);
    expect(jsonDecode(requests[3].body), {'status': 'approved', 'note': ''});
    expect(jsonDecode(requests[4].body), {'enforced': true});
    api.close();
  });

  test('suspend and restore call the API with the moderation reason', () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      return http.Response('{}', 201);
    });
    final api = ApiClient(
      baseUrl: 'https://api.example.test',
      token: () async => 'firebase-id-token',
      client: client,
    );
    final admin = ApiAdminRepository(api);

    await admin.suspend('user-1', reason: 'Repeated spam', adminId: 'admin-1');
    await admin.restore('user-1', adminId: 'admin-1');

    expect(requests.map((r) => r.method), ['POST', 'POST']);
    expect(requests.map((r) => r.url.path), [
      '/v1/admin/users/user-1/suspended',
      '/v1/admin/users/user-1/suspended',
    ]);
    expect(jsonDecode(requests.first.body),
        {'suspended': true, 'reason': 'Repeated spam'});
    expect(jsonDecode(requests.last.body), {'suspended': false});
    api.close();
  });

  test('listing inspection uses the API and sends the reviewed listing details',
      () async {
    late http.Request seen;
    final client = MockClient((request) async {
      seen = request;
      return http.Response('{}', 201);
    });
    final api = ApiClient(
      baseUrl: 'https://api.example.test',
      token: () async => 'firebase-id-token',
      client: client,
    );
    final admin = ApiAdminRepository(api);
    final listing = Property.fromMap('listing-1', {
      'title': 'Sunny room',
      'address': '12 Tahrir St',
      'university': 'Cairo University, Giza',
      'lat': 30.0,
      'lng': 31.0,
    });
    const mark = Inspection(date: '2026-12-20', note: 'Checked', at: 1);

    await admin.setInspection(listing, mark, adminId: 'admin-1');

    expect(seen.method, 'POST');
    expect(seen.url.path, '/v1/admin/listings/listing-1/inspection');
    expect(jsonDecode(seen.body), {
      'expected': {
        'title': 'Sunny room',
        'address': '12 Tahrir St',
        'university': 'Cairo University, Giza',
        'lat': 30.0,
        'lng': 31.0,
      },
      'inspection': {'date': '2026-12-20', 'note': 'Checked'},
    });
    api.close();
  });

  test('deleting a reported booking uses the admin API route', () async {
    late http.Request seen;
    final client = MockClient((request) async {
      seen = request;
      return http.Response('{}', 200);
    });
    final api = ApiClient(
      baseUrl: 'https://api.example.test',
      token: () async => 'firebase-id-token',
      client: client,
    );
    final booking = Booking(
      id: 'booking-1',
      propertyId: 'listing-1',
      propertyTitle: 'Sunny room',
      propertyPhoto: '',
      propertyRent: 3000,
      studentId: 'student-1',
      studentName: 'Sara Ali',
      studentPhone: '',
      landlordId: 'landlord-1',
      kind: BookingKind.visit,
      date: '2027-01-02',
      timeSlot: '10:00 AM',
      roomOption: '',
      notes: '',
      status: BookingStatus.pending,
      createdAt: 1,
    );

    await ApiAdminRepository(api)
        .deleteBooking(booking, adminId: 'admin-1');

    expect(seen.method, 'DELETE');
    expect(seen.url.path, '/v1/admin/bookings/booking-1');
    expect(seen.headers['authorization'], 'Bearer firebase-id-token');
    api.close();
  });
}
