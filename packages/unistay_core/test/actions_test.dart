import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

import 'fakes.dart';

Matcher _failsWith(String message) =>
    throwsA(isA<AppFailure>().having((e) => e.message, 'message', message));

class _SavingProperties extends FakePropertyRepository {
  final saved = <Property>[];

  @override
  Future<String> save(Property property, {bool keepBeds = false}) async {
    saved.add(property);
    return property.id;
  }
}

void main() {
  // 2026-11-28 is "today" for every test below.
  final now = DateTime(2026, 11, 28, 10);
  const futureDate = '2026-12-01';
  const pastDate = '2026-11-27';

  late FakeAuthRepository auth;
  late FakeBookingRepository bookings;
  late FakeReviewRepository reviews;
  late FakeUserRepository users;
  late FakePropertyRepository properties;
  late FakeChatRepository chat;
  late FakeReportRepository reportRepo;
  late FakePushGateway push;
  late UniStayActions actions;

  setUp(() {
    auth = FakeAuthRepository();
    bookings = FakeBookingRepository();
    reviews = FakeReviewRepository();
    users = FakeUserRepository();
    properties = FakePropertyRepository();
    chat = FakeChatRepository();
    reportRepo = FakeReportRepository();
    push = FakePushGateway();
    actions = UniStayActions(
      buildServices(
        auth: auth,
        bookings: bookings,
        // Notifications are never written by the client: the fake fails on any call.
        notifications: FakeNotificationRepository(),
        reviews: reviews,
        users: users,
        properties: properties,
        chat: chat,
        reports: reportRepo,
        push: push,
      ),
      clock: () => now,
    );
  });

  group('email verification gate', () {
    test('an unverified account is refused before anything is written', () async {
      auth.verified = false;
      await expectLater(
        actions.createBooking(
          me: studentProfile,
          property: sampleListing(),
          kind: BookingKind.visit,
          date: futureDate,
          timeSlot: '10:00 AM',
          notes: '',
        ),
        _failsWith('Please verify your email first.'),
      );
      await expectLater(
        actions.addReview(me: studentProfile, property: sampleListing(), stars: 4, comment: 'ok'),
        _failsWith('Please verify your email first.'),
      );
      await expectLater(
        actions.sendMessage(
          me: studentProfile,
          threadId: 't',
          propertyId: 'listing-1',
          propertyTitle: 'Sunrise',
          receiverId: 'landlord-1',
          receiverName: 'L',
          text: 'hi',
        ),
        _failsWith('Please verify your email first.'),
      );
      await expectLater(
        actions.saveProperty(studentProfile, sampleListing(), isEdit: false),
        _failsWith('Please verify your email first.'),
      );
      await expectLater(
        actions.reportListing(studentProfile, sampleListing(), 'Fake or scam listing'),
        _failsWith('Please verify your email first.'),
      );
      expect(bookings.created, isEmpty);
      expect(reviews.added, isEmpty);
      expect(chat.sent, isEmpty);
      expect(reportRepo.submitted, isEmpty);
    });

    test('requireVerified passes for a verified account', () {
      expect(actions.requireVerified, returnsNormally);
    });
  });

  group('createBooking', () {
    test('writes a visit, marks a university student as verified and records the updater', () async {
      final listing = sampleListing();
      await actions.createBooking(
        me: studentProfile,
        property: listing,
        kind: BookingKind.visit,
        date: futureDate,
        timeSlot: '10:00 AM',
        notes: '  quiet please  ',
        existing: const [],
      );

      final written = bookings.created.single;
      expect(written.timeSlot, '10:00 AM');
      expect(written.notes, 'quiet please');
      expect(written.studentVerified, isTrue);
      expect(written.updatedBy, studentProfile.id);
    });

    test('a verified account on a non-university address is not a verified student', () async {
      auth.email = 'sara@gmail.com';
      await actions.createBooking(
        me: studentProfile,
        property: sampleListing(),
        kind: BookingKind.visit,
        date: futureDate,
        timeSlot: '10:00 AM',
        notes: '',
      );
      expect(bookings.created.single.studentVerified, isFalse);
    });

    test('a move-in request uses the move-in slot instead of a visit time', () async {
      await actions.createBooking(
        me: studentProfile,
        property: sampleListing(),
        kind: BookingKind.booking,
        date: futureDate,
        timeSlot: '10:00 AM',
        notes: '',
      );
      expect(bookings.created.single.timeSlot, Booking.moveInSlot);
    });

    test('truncates notes to 1000 characters', () async {
      await actions.createBooking(
        me: studentProfile,
        property: sampleListing(),
        kind: BookingKind.visit,
        date: futureDate,
        timeSlot: '10:00 AM',
        notes: 'x' * 1500,
      );
      expect(bookings.created.single.notes.length, 1000);
    });

    test('rejects a past date before writing', () async {
      await expectLater(
        actions.createBooking(
          me: studentProfile,
          property: sampleListing(),
          kind: BookingKind.visit,
          date: pastDate,
          timeSlot: '10:00 AM',
          notes: '',
        ),
        _failsWith('Please choose a date from today onwards.'),
      );
      expect(bookings.created, isEmpty);
    });

    test('rejects a fully booked property', () async {
      await expectLater(
        actions.createBooking(
          me: studentProfile,
          property: sampleListing(availability: AvailabilityStatus.fullyBooked),
          kind: BookingKind.visit,
          date: futureDate,
          timeSlot: '10:00 AM',
          notes: '',
        ),
        _failsWith('This property is fully booked.'),
      );
      expect(bookings.created, isEmpty);
    });

    test('rejects booking your own listing', () async {
      await expectLater(
        actions.createBooking(
          me: studentProfile,
          property: sampleListing(landlordId: studentProfile.id),
          kind: BookingKind.visit,
          date: futureDate,
          timeSlot: '10:00 AM',
          notes: '',
        ),
        _failsWith('You cannot book your own listing.'),
      );
      expect(bookings.created, isEmpty);
    });

    test('rejects a second active request for the same property and kind', () async {
      await expectLater(
        actions.createBooking(
          me: studentProfile,
          property: sampleListing(),
          kind: BookingKind.visit,
          date: futureDate,
          timeSlot: '10:00 AM',
          notes: '',
          existing: [sampleBooking()],
        ),
        _failsWith('You already have an active request for this property.'),
      );
      expect(bookings.created, isEmpty);
    });

    test('ignores other students\' bookings when checking for duplicates', () async {
      await actions.createBooking(
        me: studentProfile,
        property: sampleListing(),
        kind: BookingKind.visit,
        date: futureDate,
        timeSlot: '10:00 AM',
        notes: '',
        existing: [sampleBooking(studentId: 'someone-else')],
      );
      expect(bookings.created, hasLength(1));
    });
  });

  group('updateBookingStatus', () {
    test('passes the acting user as updatedBy and writes no notification', () async {
      final booking = sampleBooking(studentId: 'student-1');
      await actions.updateBookingStatus(
        me: const UserProfile(id: 'landlord-1', name: 'L', email: 'l@x.com', role: UserRole.landlord),
        booking: booking,
        status: BookingStatus.accepted,
      );
      expect(bookings.statusUpdates.single,
          (id: booking.id, status: BookingStatus.accepted, updatedBy: 'landlord-1'));
    });

    test('an unverified account can cancel but not accept or reschedule', () async {
      auth.verified = false;
      final booking = sampleBooking(studentId: 'student-1');
      for (final status in [BookingStatus.accepted, BookingStatus.pending]) {
        await expectLater(
          actions.updateBookingStatus(me: studentProfile, booking: booking, status: status),
          _failsWith('Please verify your email first.'),
        );
      }
      expect(bookings.statusUpdates, isEmpty);

      await actions.updateBookingStatus(me: studentProfile, booking: booking, status: BookingStatus.cancelled);
      expect(bookings.statusUpdates.single.status, BookingStatus.cancelled);
    });
  });

  group('a listing hidden from students', () {
    const unavailable = 'This listing is not available right now.';
    const landlord = UserProfile(id: 'landlord-1', name: 'L', email: 'l@x.com', role: UserRole.landlord);

    test('takes no request, even when the copy on screen still shows it', () async {
      properties.stored = sampleListing().copyWith(hidden: true);
      for (final kind in BookingKind.values) {
        await expectLater(
          actions.createBooking(
            me: studentProfile,
            property: sampleListing(),
            kind: kind,
            date: futureDate,
            timeSlot: '10:00 AM',
            notes: '',
          ),
          throwsA(isA<AppFailure>()
              .having((e) => e.code, 'code', FailureCodes.listingHidden)
              .having((e) => e.message, 'message', unavailable)),
        );
      }
      expect(bookings.created, isEmpty);
    });

    test('takes no request when only the copy on screen says it is hidden', () async {
      await expectLater(
        actions.createBooking(
          me: studentProfile,
          property: sampleListing().copyWith(hidden: true),
          kind: BookingKind.visit,
          date: futureDate,
          timeSlot: '10:00 AM',
          notes: '',
        ),
        _failsWith(unavailable),
      );
      expect(bookings.created, isEmpty);
    });

    test('sends no reschedule and no accept, but cancels and rejects', () async {
      properties.stored = sampleListing().copyWith(hidden: true);
      final booking = sampleBooking();
      await expectLater(
        actions.updateBookingStatus(
            me: studentProfile, booking: booking, status: BookingStatus.pending, date: '2026-12-05'),
        _failsWith(unavailable),
      );
      await expectLater(
        actions.updateBookingStatus(me: landlord, booking: booking, status: BookingStatus.accepted),
        _failsWith(unavailable),
      );
      expect(bookings.statusUpdates, isEmpty);

      await actions.updateBookingStatus(me: studentProfile, booking: booking, status: BookingStatus.cancelled);
      await actions.updateBookingStatus(me: landlord, booking: booking, status: BookingStatus.rejected);
      expect([for (final u in bookings.statusUpdates) u.status],
          [BookingStatus.cancelled, BookingStatus.rejected]);
    });

    test('a shown listing is accepted and rescheduled as before', () async {
      properties.stored = sampleListing();
      for (final status in [BookingStatus.pending, BookingStatus.accepted]) {
        await actions.updateBookingStatus(me: studentProfile, booking: sampleBooking(), status: status);
      }
      expect(bookings.statusUpdates, hasLength(2));
    });

    test('its owner can still save it', () async {
      final repository = _SavingProperties();
      await UniStayActions(buildServices(auth: auth, properties: repository), clock: () => now)
          .saveProperty(landlord, sampleListing().copyWith(hidden: true), isEdit: true);
      expect(repository.saved.single.toEditableMap().containsKey('hidden'), isFalse);
    });
  });

  group('addReview', () {
    test('rejects a blank comment before writing', () async {
      await expectLater(
        actions.addReview(me: studentProfile, property: sampleListing(), stars: 4, comment: '   '),
        _failsWith('Please write a short comment.'),
      );
      expect(reviews.added, isEmpty);
    });

    test('clamps stars to 1..5 and truncates long comments', () async {
      await actions.addReview(
        me: studentProfile,
        property: sampleListing(),
        stars: 9,
        comment: 'c' * (Review.maxCommentLength + 50),
      );
      final review = reviews.added.single;
      expect(review.rating, 5);
      expect(review.categories.security, 5);
      expect(review.comment.length, Review.maxCommentLength);
    });

    test('uses the given per-category ratings when provided', () async {
      await actions.addReview(
        me: studentProfile,
        property: sampleListing(),
        stars: 3,
        comment: 'Fine',
        categories: const ReviewCategories(
          security: 5,
          cleanliness: 4,
          electricity: 3,
          water: 2,
          landlord: 1,
          value: 4,
        ),
      );
      expect(reviews.added.single.categories.landlord, 1);
    });

    test('sets verifiedStudent only for a verified university address', () async {
      await actions.addReview(
          me: studentProfile, property: sampleListing(), stars: 4, comment: 'Good');
      expect(reviews.added.single.verifiedStudent, isTrue);

      auth.email = 'sara@gmail.com';
      await actions.addReview(
          me: studentProfile, property: sampleListing(), stars: 4, comment: 'Good');
      expect(reviews.added.last.verifiedStudent, isFalse);
    });
  });

  group('sendMessage', () {
    test('stores the message under the id the caller chose, so a second try cannot add another', () async {
      final id = ChatMessage.newId();
      Future<void> send() => actions.sendMessage(
            me: studentProfile,
            id: id,
            threadId: 'listing-1__landlord-1__student-1',
            propertyId: 'listing-1',
            propertyTitle: 'Flat',
            receiverId: 'landlord-1',
            receiverName: 'Owner',
            text: 'Hello',
          );
      await send();
      await send();

      expect([for (final m in chat.sent) m.id], [id, id]);
      expect(id, hasLength(20));
      expect(ChatMessage.newId(), isNot(id));
    });

    test('trims the text and sends it without notifications', () async {
      await actions.sendMessage(
        me: studentProfile,
        threadId: 't1',
        propertyId: 'listing-1',
        propertyTitle: 'Sunrise',
        receiverId: 'landlord-1',
        receiverName: 'L',
        text: '  hello  ',
      );
      expect(chat.sent.single.text, 'hello');
    });
  });

  group('reportListing', () {
    test('files one report under the reporter id', () async {
      await actions.reportListing(studentProfile, sampleListing(), ' Fake or scam listing ');
      final report = reportRepo.submitted.single;
      expect(report.reason, 'Fake or scam listing');
      expect(report.reporterId, studentProfile.id);
      expect(report.landlordId, 'landlord-1');
      expect(report.status, 'open');
    });

    test('rejects a blank reason', () async {
      await expectLater(
        actions.reportListing(studentProfile, sampleListing(), '  '),
        _failsWith('Please choose a reason.'),
      );
      expect(reportRepo.submitted, isEmpty);
    });
  });

  group('recordView', () {
    test('counts the view for the signed-in user', () async {
      await actions.recordView(studentProfile, 'listing-1');
      expect(properties.viewed, ['listing-1']);
      expect(properties.viewedBy, [studentProfile.id]);
      expect(users.historyWrites.single, ['listing-1']);
    });

    test('counts nothing for a signed-out visitor', () async {
      await actions.recordView(null, 'listing-1');
      expect(properties.viewed, isEmpty);
    });

    test('saves the history first and does not wait for the view counter', () async {
      final log = <String>[];
      users = FakeUserRepository(log: log);
      properties = FakePropertyRepository(log: log)..hangOnIncrementViews = true;
      actions = UniStayActions(buildServices(users: users, properties: properties));

      await actions.recordView(studentProfile, 'listing-1').timeout(const Duration(seconds: 1));

      expect(log, ['saveHistory', 'incrementViews']);
      expect(users.historyWrites.single, ['listing-1']);
    });

    test('counts the view without waiting for the history write', () async {
      users.hangOnSaveHistory = true;

      unawaited(actions.recordView(studentProfile, 'listing-1'));

      expect(users.historyWrites.single, ['listing-1']);
      expect(properties.viewed, ['listing-1']);
    });

    test('saves the history when counting the view fails', () async {
      properties.failIncrementViews = true;

      await actions.recordView(studentProfile, 'listing-1');

      expect(users.historyWrites.single, ['listing-1']);
    });
  });

  group('recently viewed history', () {
    final me = studentProfile.copyWith(recentlyViewed: ['p1', 'p2', 'p3']);

    test('removing one listing keeps the order of the rest', () async {
      await actions.removeRecentlyViewed(me, 'p2');
      expect(users.historyWrites.single, ['p1', 'p3']);
    });

    test('clearing saves an empty history', () async {
      await actions.clearRecentlyViewed(me);
      expect(users.historyWrites.single, isEmpty);
    });
  });

  group('signOut', () {
    test('disables push for the user before signing out', () async {
      final log = <String>[];
      auth = FakeAuthRepository(log: log);
      push = FakePushGateway(log: log);
      actions = UniStayActions(buildServices(auth: auth, push: push));
      auth.emitUid(studentProfile.id);

      await actions.signOut();

      expect(log, ['disable:${studentProfile.id}', 'signOut']);
      expect(auth.signOutCalls, 1);
    });

    testWidgets('signs out when removing the push token never completes', (tester) async {
      auth = FakeAuthRepository();
      push = FakePushGateway(hangOnDisable: true);
      actions = UniStayActions(buildServices(auth: auth, push: push));
      auth.emitUid(studentProfile.id);

      unawaited(actions.signOut());
      await tester.pump();
      expect(auth.signOutCalls, 0);

      await tester.pump(pushCleanupTimeout);
      expect(auth.signOutCalls, 1);
    });
  });

  group('changePassword', () {
    test('registers the device for push again after the change', () async {
      await actions.changePassword(studentProfile, 'new-password');
      expect(auth.passwordChanges, ['new-password']);
      expect(push.enabledFor, [studentProfile.id]);
    });

    test('does not enable push for an unverified account', () async {
      auth.verified = false;
      await actions.changePassword(studentProfile, 'new-password');
      expect(push.enabledFor, isEmpty);
    });

    test('does not enable push for a profile that turned it off', () async {
      await actions.changePassword(studentProfile.copyWith(pushEnabled: false), 'new-password');
      expect(push.enabledFor, isEmpty);
    });
  });

  group('syncLanguage', () {
    test('saves only the language field when it differs from the profile', () async {
      await actions.syncLanguage(studentProfile, 'ar');
      expect(users.languageWrites, [(studentProfile.id, 'ar')]);
      expect(users.savedProfiles, isEmpty);
    });

    test('does nothing when the language already matches or is unknown', () async {
      await actions.syncLanguage(studentProfile, 'en');
      await actions.syncLanguage(studentProfile, 'fr');
      expect(users.languageWrites, isEmpty);
    });
  });

  group('repairFavorites', () {
    test('re-saves the favorites of a verified account', () async {
      await actions.repairFavorites(studentProfile.copyWith(favorites: ['listing-1']));
      expect(users.repairs.single.$1, studentProfile.id);
      expect(users.repairs.single.$2, ['listing-1']);
    });

    test('does nothing before the email is verified', () async {
      auth.verified = false;
      await actions.repairFavorites(studentProfile.copyWith(favorites: ['listing-1']));
      expect(users.repairs, isEmpty);
    });

    test('runs once for each account on the device, also after a sign out, and again after a failure', () async {
      SharedPreferences.setMockInitialValues({});
      final local = LocalStore();
      UniStayActions start() => UniStayActions(buildServices(auth: auth, users: users, local: local));
      final me = studentProfile.copyWith(favorites: ['listing-1']);

      users.repairFailure = StateError('offline');
      await start().repairFavorites(me);
      users.repairFailure = null;
      await start().repairFavorites(me);
      expect(users.repairs, hasLength(2));

      // Later starts of the app read nothing, also after signing out cleared what the account saved.
      await local.clearAll();
      await start().repairFavorites(me);
      await start().repairFavorites(me);
      expect(users.repairs, hasLength(2));
      // The account id itself is not what is left behind.
      final prefs = await SharedPreferences.getInstance();
      expect([for (final k in prefs.getKeys()) '$k ${prefs.get(k)}'].join(), isNot(contains(me.id)));

      await start().repairFavorites(const UserProfile(
          id: 'another', name: 'A', email: 'a@x.test', role: UserRole.student, favorites: ['listing-1']));
      expect(users.repairs, hasLength(3));
    });
  });

  group('blockUser', () {
    const landlord = UserProfile(
      id: 'landlord-1',
      name: 'Landlord',
      email: 'landlord@example.com',
      role: UserRole.landlord,
    );

    test('a landlord blocks a student and rejects the pending requests', () async {
      bookings.pending = [sampleBooking(studentId: 'student-1')];
      await actions.blockUser(landlord, otherId: 'student-1', name: 'Sara Adel');

      expect(chat.blocked.single.id, 'student-1');
      expect(bookings.statusUpdates.single,
          (id: 'existing-1', status: BookingStatus.rejected, updatedBy: 'landlord-1'));
    });

    test('a refused rejection does not fail the block', () async {
      bookings.pending = [sampleBooking(studentId: 'student-1')];
      bookings.refuseUpdates = true;
      await actions.blockUser(landlord, otherId: 'student-1', name: 'Sara Adel');

      expect(chat.blocked.single.id, 'student-1');
      expect(bookings.statusUpdates, isEmpty);
    });

    test('a student blocks a landlord and cancels the pending requests', () async {
      bookings.pending = [sampleBooking()];
      await actions.blockUser(studentProfile, otherId: 'landlord-1', name: 'Landlord');

      expect(chat.blocked.single.id, 'landlord-1');
      expect(bookings.statusUpdates.single,
          (id: 'existing-1', status: BookingStatus.cancelled, updatedBy: 'student-1'));
    });
  });

  group('reportMessage', () {
    const message = ChatMessage(
      id: 'msg-1',
      threadId: 'listing-1__landlord-1__student-1',
      propertyId: 'listing-1',
      propertyTitle: 'Sunrise Residence',
      senderId: 'landlord-1',
      senderName: 'Landlord',
      receiverId: 'student-1',
      receiverName: 'Sara Adel',
      text: '  Pay me in advance  ',
      createdAt: 1,
      read: false,
    );

    test('files an open report with the stored text unchanged', () async {
      await actions.reportMessage(studentProfile, message, ' Spam or scam ');

      final report = reportRepo.submittedMessages.single;
      expect(report.id, 'msg-1__student-1');
      expect(report.messageId, 'msg-1');
      expect(report.reporterId, 'student-1');
      expect(report.senderId, 'landlord-1');
      expect(report.text, '  Pay me in advance  ');
      expect(report.reason, 'Spam or scam');
      expect(report.status, 'open');
    });

    test('an unverified account cannot report', () async {
      auth.verified = false;
      await expectLater(
        actions.reportMessage(studentProfile, message, 'Spam or scam'),
        throwsA(isA<AppFailure>().having((e) => e.code, 'code', FailureCodes.verifyEmailFirst)),
      );
      expect(reportRepo.submittedMessages, isEmpty);
    });
  });

  group('reportReview', () {
    const review = Review(
      id: 'listing-1__student-2',
      propertyId: 'listing-1',
      userId: 'student-2',
      userName: 'Omar',
      rating: 1,
      categories: ReviewCategories.uniform(1),
      comment: '  Awful people  ',
      createdAt: 1,
    );

    test('files an open report that copies the stored review', () async {
      await actions.reportReview(studentProfile, review, ' Spam or scam ');

      final report = reportRepo.submittedReviews.single;
      expect(report.id, 'listing-1__student-2__student-1');
      expect(report.reviewId, review.id);
      expect(report.propertyId, 'listing-1');
      expect(report.authorId, 'student-2');
      expect(report.reporterId, 'student-1');
      expect(report.text, '  Awful people  ');
      expect(report.reason, 'Spam or scam');
      expect(report.status, 'open');
      expect(report.isAbout(review), isTrue);
    });

    test('an unverified account or an empty reason files nothing', () async {
      Matcher refused(String code) => throwsA(isA<AppFailure>().having((e) => e.code, 'code', code));
      await expectLater(
          actions.reportReview(studentProfile, review, '  '), refused(FailureCodes.reasonRequired));
      auth.verified = false;
      await expectLater(
          actions.reportReview(studentProfile, review, 'Spam or scam'), refused(FailureCodes.verifyEmailFirst));
      expect(reportRepo.submittedReviews, isEmpty);
    });
  });

  group('toggleFavorite', () {
    test('saves a favorite and reports it as saved', () async {
      final saved = await actions.toggleFavorite(studentProfile, 'listing-1');
      expect(saved, isTrue);
      expect(users.setFavoriteCalls.single, (studentProfile.id, 'listing-1', true));
    });

    test('removes an existing favorite and reports it as unsaved', () async {
      final fav = studentProfile.copyWith(favorites: const ['listing-1']);
      final saved = await actions.toggleFavorite(fav, 'listing-1');
      expect(saved, isFalse);
      expect(users.setFavoriteCalls.single, (studentProfile.id, 'listing-1', false));
    });
  });

  group('syncListingContact', () {
    test('pushes the contact for a landlord', () async {
      const landlord = UserProfile(id: 'landlord-1', name: 'L', email: 'l@x.com', role: UserRole.landlord);
      await actions.syncListingContact(landlord);
      expect(properties.contactSyncedFor, ['landlord-1']);
    });

    test('does nothing for a student', () async {
      await actions.syncListingContact(studentProfile);
      expect(properties.contactSyncedFor, isEmpty);
    });

    // It no longer swallows silently: null tells the screen to report it (see refusal_test.dart).
    test('a failed contact sync does not throw', () async {
      properties.failContactSync = true;
      const landlord = UserProfile(id: 'landlord-1', name: 'L', email: 'l@x.com', role: UserRole.landlord);
      await expectLater(actions.syncListingContact(landlord), completion(isNull));
    });
  });
}
