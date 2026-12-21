// Runs the Dart side against a REAL API process, so that the two agree on every field. Skipped unless
// UNISTAY_API_E2E_URL is set. To run it (memory mode, nothing is kept):
//
//   cd api && npm run build && JWT_SECRET=$(node -e "console.log('x'.repeat(40))") PORT=3456 node dist/main.js &
//   cd packages/unistay_core && flutter test --dart-define=UNISTAY_API_E2E_URL=http://localhost:3456 test/api_e2e_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

const _url = String.fromEnvironment('UNISTAY_API_E2E_URL');

void main() {
  test('a landlord lists, a student finds it, the phone stays private', () async {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    Future<ApiClient> person(String role) async {
      final anon = ApiClient(baseUrl: _url, token: () async => null);
      final r = await anon.post('/v1/auth/register', {
        'email': '$role$stamp@example.test', 'password': 'a-long-enough-pass', 'name': 'Test $role', 'role': role,
      }) as Map;
      final token = r['accessToken'] as String;
      return ApiClient(baseUrl: _url, token: () async => token);
    }

    final landlordApi = await person('landlord');
    final studentApi = await person('student');
    final landlord = ApiPropertyRepository(landlordApi, _Nothing());
    final student = ApiPropertyRepository(studentApi, _Nothing());

    final draft = Property.fromMap('', {
      'title': 'E2E room', 'address': '12 Tahrir St', 'area': 'Dokki', 'university': 'Cairo University, Giza',
      'monthlyRent': 3100, 'type': 'Private Room', 'gender': 'Any', 'furnished': true, 'rooms': 2, 'availableBeds': 2,
      'availability': 'Available', 'amenities': ['WiFi'], 'photos': ['https://img.example.test/a.jpg'], 'distanceKm': 1.5,
      'nearbyServices': [
        {'name': 'Metro', 'type': NearbyServiceType.values.first.value, 'distance': '5 min'},
      ],
      'landlordPhone': '+20 100 000 0000',
    });
    final id = await landlord.save(draft);
    expect(id, isNotEmpty);

    final page = await student.search(const FilterState(maxRent: 4000), 'e2e');
    expect(page.items.map((p) => p.id), contains(id));
    final found = page.items.firstWhere((p) => p.id == id);
    expect(found.title, 'E2E room');
    expect(found.monthlyRent, 3100);
    expect(found.furnished, isTrue);
    expect(found.landlordPhone, '', reason: 'the owner\'s number is not in what students read');
    expect(found.nearbyServices.single.name, 'Metro');
    expect((await student.search(const FilterState(maxRent: 4000, minRent: 3500), 'e2e')).items.where((p) => p.id == id), isEmpty);

    expect(await student.contactPhone(id), isNull);
    expect(await landlord.contactPhone(id), '+20 100 000 0000');
    await student.incrementViews(id, 'x');
    expect((await student.getById(id))!.views, 1);

    await landlord.setAvailability(id, AvailabilityStatus.fewLeft, availableBeds: 1);
    expect((await student.getById(id))!.availability, AvailabilityStatus.fewLeft);
    expect((await landlord.allByLandlord('me')).map((p) => p.id), contains(id));

    await landlord.delete(found);
    expect(await student.getById(id), isNull);
    await expectLater(landlord.save(Property.fromMap('', {...draft.toMap(), 'monthlyRent': -1})), throwsA(isA<AppFailure>()));
  }, skip: _url.isEmpty ? 'set UNISTAY_API_E2E_URL to run against a real API' : null);

  test('a student asks to visit, the landlord answers with a reason, reviews wait for a stay', () async {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    Future<ApiClient> person(String role) async {
      final r = await ApiClient(baseUrl: _url, token: () async => null).post('/v1/auth/register', {
        'email': '$role$stamp@example.test', 'password': 'a-long-enough-pass', 'name': 'Test $role', 'role': role,
      }) as Map;
      final token = r['accessToken'] as String;
      return ApiClient(baseUrl: _url, token: () async => token);
    }

    final landlordApi = await person('landlord');
    final studentApi = await person('student');
    final listings = ApiPropertyRepository(landlordApi, _Nothing());
    final landlordBookings = ApiBookingRepository(landlordApi, _NothingBookings());
    final studentBookings = ApiBookingRepository(studentApi, _NothingBookings());
    final studentReviews = ApiReviewRepository(studentApi, _NothingReviews());

    final pid = await listings.save(Property.fromMap('', {
      'title': 'E2E visit room', 'address': '1 Nile St', 'area': 'Giza', 'university': 'Cairo University, Giza', 'monthlyRent': 2500,
      'type': 'Private Room', 'gender': 'Any', 'availableBeds': 1, 'availability': 'Available',
    }));
    final me = (await studentApi.get('/v1/me') as Map)['id'] as String;
    final owner = (await landlordApi.get('/v1/me') as Map)['id'] as String;
    final day = DateTime.now().add(const Duration(days: 3)).toIso8601String().substring(0, 10);
    final id = await studentBookings.create(Booking.fromMap('', {
      'propertyId': pid, 'kind': 'visit', 'date': day, 'timeSlot': '10:00 AM', 'roomOption': '', 'notes': 'hello',
    }));
    expect(id, isNotEmpty);

    final pending = await landlordBookings.watchPendingForLandlord(owner, limit: 10).first;
    expect(pending.map((b) => b.id), contains(id));
    final seen = pending.firstWhere((b) => b.id == id);
    expect(seen.propertyTitle, 'E2E visit room');
    expect(seen.studentId, me);
    expect(seen.status, BookingStatus.pending);
    expect(seen.studentVerified, isFalse, reason: 'no confirmed university address');

    await expectLater(studentBookings.create(Booking.fromMap('', {'propertyId': pid, 'kind': 'visit', 'date': day, 'timeSlot': '10:00 AM'})),
        throwsA(isA<AppFailure>().having((f) => f.code, 'code', 'already-exists')));

    await landlordBookings.updateStatus(id, BookingStatus.rejected, updatedBy: 'x', rejectReason: 'date', rejectNote: 'Try the week after');
    final rejected = (await studentBookings.watchById(id).first)!;
    expect(rejected.status, BookingStatus.rejected);
    expect(rejected.rejectReason, 'date');
    expect(rejected.rejectNote, 'Try the week after');
    await expectLater(studentBookings.updateStatus(id, BookingStatus.cancelled, updatedBy: me), throwsA(isA<AppFailure>()));

    final second = await studentBookings.create(Booking.fromMap('', {'propertyId': pid, 'kind': 'visit', 'date': day, 'timeSlot': '11:00 AM'}));
    await studentBookings.updateStatus(second, BookingStatus.pending, updatedBy: me, date: day, timeSlot: '01:00 PM');
    expect((await studentBookings.watchById(second).first)!.timeSlot, '01:00 PM');
    await studentBookings.updateStatus(second, BookingStatus.cancelled, updatedBy: me);
    expect((await studentBookings.watchForStudent(me, limit: 10).first).map((b) => b.status), everyElement(isNot(BookingStatus.accepted)));

    expect(await studentReviews.canReview(pid, me), isFalse);
    expect(await studentReviews.starCounts(pid), {1: 0, 2: 0, 3: 0, 4: 0, 5: 0});
    await expectLater(
      studentReviews.add(Review.fromMap('${pid}__$me', {
        'propertyId': pid, 'userId': me, 'userName': 'x', 'rating': 5, 'comment': 'No stay yet',
        'categories': {'security': 5, 'cleanliness': 5, 'electricity': 5, 'water': 5, 'landlord': 5, 'value': 5},
      })),
      throwsA(isA<AppFailure>().having((f) => f.code, 'code', 'permission-denied')),
    );
  }, skip: _url.isEmpty ? 'set UNISTAY_API_E2E_URL to run against a real API' : null);

  test('a student writes, the owner answers, saved places and blocks work against the real API', () async {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    Future<ApiClient> person(String role) async {
      final r = await ApiClient(baseUrl: _url, token: () async => null).post('/v1/auth/register', {
        'email': '$role$stamp@example.test', 'password': 'a-long-enough-pass', 'name': 'Test $role', 'role': role,
      }) as Map;
      final token = r['accessToken'] as String;
      return ApiClient(baseUrl: _url, token: () async => token);
    }

    final landlordApi = await person('landlord');
    final studentApi = await person('student');
    final listings = ApiPropertyRepository(landlordApi, _Nothing());
    final studentChat = ApiChatRepository(studentApi);
    final landlordChat = ApiChatRepository(landlordApi);
    final pid = await listings.save(Property.fromMap('', {
      'title': 'E2E chat room', 'address': '1 Nile St', 'area': 'Giza', 'university': 'Cairo University, Giza', 'monthlyRent': 2500,
      'type': 'Private Room', 'gender': 'Any', 'availableBeds': 1, 'availability': 'Available',
    }));
    final me = (await studentApi.get('/v1/me') as Map)['id'] as String;
    final owner = (await landlordApi.get('/v1/me') as Map)['id'] as String;
    final thread = ChatMessage.threadIdFor(pid, me, owner);
    ChatMessage msg(String from, String to, String text) => ChatMessage(
          id: '', threadId: thread, propertyId: pid, propertyTitle: 'E2E chat room', senderId: from, senderName: '', receiverId: to,
          receiverName: '', text: text, createdAt: 0, read: false,
        );

    expect(await landlordChat.contact(landlordId: owner, studentId: me), isNull);
    await expectLater(landlordChat.send(msg(owner, me, 'first?')), throwsA(isA<AppFailure>()));
    await studentChat.send(msg(me, owner, 'Is it free in January?'));
    expect((await landlordChat.contact(landlordId: owner, studentId: me))?.studentName, 'Test student');

    final unread = await landlordChat.watchUnread(owner, limit: 10).first;
    expect(unread.single.text, 'Is it free in January?');
    expect(unread.single.threadId, thread);
    expect((await landlordChat.watchUnread(owner, limit: 10).first).length, 1, reason: 'looking at the list does not read it');

    final list = await landlordChat.watchConversations(owner, limit: 10).first;
    expect(list.single.id, thread);
    expect(list.single.unreadFor(owner), 1);
    expect(list.single.lastSenderId, me);
    await landlordChat.send(msg(owner, me, 'Yes!'));
    final read = await landlordChat.watchThread(owner, thread, limit: 10).first;
    expect(read.map((m) => m.text), ['Is it free in January?', 'Yes!']);
    expect(read.first.senderId, me);
    expect(await landlordChat.watchUnread(owner, limit: 10).first, isEmpty);
    expect((await studentChat.watchThread(me, thread, limit: 1).first).single.text, 'Yes!');

    await studentChat.block(me, BlockedUser(id: owner, name: 'Owner', createdAt: 0));
    expect((await studentChat.watchBlocked(me).first).map((b) => b.id), [owner]);
    await expectLater(studentChat.send(msg(me, owner, 'blocked')), throwsA(isA<AppFailure>()));
    await studentChat.unblock(me, owner);
    await studentChat.send(msg(me, owner, 'back'));

    // The same message sent twice is stored once.
    final again = ChatMessage(
      id: ChatMessage.newId(), threadId: thread, propertyId: pid, propertyTitle: '', senderId: me, senderName: '', receiverId: owner,
      receiverName: '', text: 'only once', createdAt: 0, read: false,
    );
    await studentChat.send(again);
    await studentChat.send(again);
    final mine = await studentChat.watchThread(me, thread, limit: 50).first;
    expect(mine.where((m) => m.text == 'only once').length, 1);
    expect(mine.last.senderName, 'Test student');

    final reports = ApiReportRepository(landlordApi, _NothingReports());
    final target = mine.last;
    await reports.submitMessage(MessageReport(id: '', messageId: target.id, reporterId: owner, senderId: me, text: target.text, reason: 'spam', status: 'open', createdAt: 0));

    final support = ApiSupportRepository(studentApi);
    final ticketId = await support.open(
        me: UserProfile(id: me, name: 'Test student', email: 's@x.test', role: UserRole.student),
        category: SupportCategory.account, subject: 'Help', text: 'Please help');
    expect((await support.watchMine(me).first).single.id, ticketId);
    await support.send(ticketId, senderId: me, text: 'More detail', fromSupport: false);
    expect((await support.watchMessages(ticketId).first).map((m) => m.text), ['Please help', 'More detail']);
    await support.setClosed(ticketId, true);
    expect((await support.watch(ticketId).first)!.status, SupportStatus.closed);

    final users = ApiUserRepository(studentApi, _NothingUsers(), pollEvery: const Duration(minutes: 5));
    await users.setFavorite(me, pid, true);
    expect(((await studentApi.get('/v1/favourites')) as List).map((p) => (p as Map)['id']), [pid]);
    await users.setFavorite(me, pid, false);
    expect((await studentApi.get('/v1/favourites')) as List, isEmpty);
  }, skip: _url.isEmpty ? 'set UNISTAY_API_E2E_URL to run against a real API' : null);

  test('search around a campus, numbers, a request report and deleting an account against the real API', () async {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    Future<ApiClient> person(String role) async {
      final r = await ApiClient(baseUrl: _url, token: () async => null).post('/v1/auth/register', {
        'email': '$role$stamp@example.test', 'password': 'a-long-enough-pass', 'name': 'Test $role', 'role': role,
      }) as Map;
      final token = r['accessToken'] as String;
      return ApiClient(baseUrl: _url, token: () async => token);
    }

    final landlordApi = await person('landlord');
    final studentApi = await person('student');
    final mine = ApiPropertyRepository(landlordApi, _Nothing());
    final theirs = ApiPropertyRepository(studentApi, _Nothing());
    final campus = Catalog.selectableUniversities.firstWhere((u) => Catalog.locationOf(u) != null);
    final at = Catalog.locationOf(campus)!;
    final pid = await mine.save(Property.fromMap('', {
      'title': 'E2E near room $stamp', 'address': '1 Nile St', 'area': 'Giza', 'university': campus, 'monthlyRent': 2500,
      'type': 'Private Room', 'gender': 'Any', 'availableBeds': 1, 'availability': 'Available', 'lat': at.lat, 'lng': at.lng,
    }));
    expect((await theirs.nearest(university: campus, limit: 50)).map((p) => p.id), contains(pid));

    final account = ApiAccount(landlordApi, () async => (uid: 'x', name: 'Renamed Owner', role: 'landlord', phone: '+20 1', avatarUrl: null));
    await mine.allByLandlord('me');
    expect((await theirs.getById(pid))!.landlordName, 'Renamed Owner');

    await theirs.incrementViews(pid, 'x');
    final today = DateTime.now().subtract(const Duration(days: 2)).toIso8601String().substring(0, 10).replaceAll('-', '');
    expect((await mine.dailyStats(pid, landlordId: 'me', fromDay: today)).single.views, 1);

    final day = DateTime.now().add(const Duration(days: 3)).toIso8601String().substring(0, 10);
    final bookings = ApiBookingRepository(studentApi, _NothingBookings());
    final bid = await bookings.create(Booking.fromMap('', {'propertyId': pid, 'kind': 'visit', 'date': day, 'timeSlot': '10:00 AM'}));
    final reports = ApiReportRepository(landlordApi, _NothingReports(), bookings: true);
    final report = BookingReport(id: '', bookingId: bid, propertyId: pid, propertyTitle: '', studentId: 's', landlordId: 'l', reporterId: 'l', text: '', reason: 'spam', status: 'open', createdAt: 0);
    await reports.submitBooking(report);
    await expectLater(reports.submitBooking(report), throwsA(isA<AppFailure>().having((f) => f.code, 'code', FailureCodes.bookingAlreadyReported)));

    final erase = await account.prepareErase();
    await erase();
    expect(await theirs.getById(pid), isNull);
  }, skip: _url.isEmpty ? 'set UNISTAY_API_E2E_URL to run against a real API' : null);

  test('a landlord orders a plan and sends a receipt against the real API', () async {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final r = await ApiClient(baseUrl: _url, token: () async => null).post('/v1/auth/register', {
      'email': 'payer$stamp@example.test', 'password': 'a-long-enough-pass', 'name': 'Test payer', 'role': 'landlord',
    }) as Map;
    final api = ApiClient(baseUrl: _url, token: () async => r['accessToken'] as String);
    final me = (await api.get('/v1/me') as Map)['id'] as String;
    final repo = ApiBillingRepository(api,
        upload: ({required landlordId, required bytes, required fileName}) async => 'receipts/$landlordId/$fileName',
        urlOf: (p) async => p);
    expect((await repo.watchCatalog().first).items, isEmpty);
    expect((await repo.watchBilling(me).first).planId, isEmpty);
    expect(await repo.watchOrders(me).first, isEmpty);
    await expectLater(repo.createOrder(itemId: 'nothing'), throwsA(isA<AppFailure>()));
    await expectLater(repo.approveOrder('x'), throwsA(isA<AppFailure>()));
  }, skip: _url.isEmpty ? 'set UNISTAY_API_E2E_URL to run against a real API' : null);

}

class _Nothing implements PropertyRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnsupportedError('Firestore is not reached in this test: ${invocation.memberName}');
}

class _NothingBookings implements BookingRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnsupportedError('Firestore is not reached in this test: ${invocation.memberName}');
}

class _NothingReviews implements ReviewRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnsupportedError('Firestore is not reached in this test: ${invocation.memberName}');
}

class _NothingUsers implements UserRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnsupportedError('Firestore is not reached in this test: ${invocation.memberName}');
}

class _NothingReports implements ReportRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnsupportedError('Firestore is not reached in this test: ${invocation.memberName}');
}
