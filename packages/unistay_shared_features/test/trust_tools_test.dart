// The tenancy agreement draft in both languages, and what either party of a request can open from
// it: the draft and a report.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

final _en = lookupAppLocalizations(const Locale('en'));
final _ar = lookupAppLocalizations(const Locale('ar'));

const _student = UserProfile(id: 'student-1', name: 'Sara Adel', email: 's@x.test', role: UserRole.student);

Booking _booking({BookingKind kind = BookingKind.booking, BookingStatus status = BookingStatus.accepted}) => Booking(
      id: 'b1',
      propertyId: 'p1',
      propertyTitle: 'Nile View Flat',
      propertyPhoto: '',
      propertyRent: 3500,
      studentId: 'student-1',
      studentName: 'Sara Adel',
      studentPhone: '',
      landlordId: 'landlord-1',
      kind: kind,
      date: '2027-01-10',
      timeSlot: Booking.moveInSlot,
      durationMonths: 9,
      roomOption: '',
      notes: 'My notes',
      status: status,
      createdAt: 0,
    );

final _listing = Property.fromMap('p1', {
  'title': 'Nile View Flat',
  'address': '12 Tahrir St',
  'monthlyRent': 3600,
  'deposit': 4000,
  'type': PropertyType.apartment.label,
  'rules': ['No smoking'],
  'landlordName': 'On the listing',
});

class _Properties implements PropertyRepository {
  bool fails = false;

  @override
  Future<Property?> getById(String id) async {
    if (fails) throw StateError('unavailable');
    return _listing;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Chat implements ChatRepository {
  @override
  Future<ChatContact?> contact({required String landlordId, required String studentId}) async => const ChatContact(
      landlordId: 'landlord-1', studentId: 'student-1', landlordName: 'Omar Hassan', studentName: 'Sara Adel', createdAt: 0);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Reports implements ReportRepository {
  final filed = <BookingReport>[];

  @override
  Future<void> submitBooking(BookingReport report) async => filed.add(report);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pump(WidgetTester tester, Booking booking,
    {_Reports? reports, _Properties? properties, Size size = const Size(800, 6000), double textScale = 1}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final users = FakeUserRepository(profile: _student);
  final services = UniStayServices(
    auth: FakeAuthRepository(uid: _student.id),
    users: users,
    properties: properties ?? _Properties(),
    reviews: UnusedReviewRepository(),
    bookings: UnusedBookingRepository(),
    chat: _Chat(),
    notifications: UnusedNotificationRepository(),
    reports: reports ?? _Reports(),
    admin: _Admin(),
    devices: FakeDeviceRepository(),
    push: FakePushGateway(),
  );
  final session = SessionCubit(auth: services.auth, users: users);
  addTearDown(session.close);
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: BlocProvider<SessionCubit>.value(
        value: session,
        child: MaterialApp(
          theme: AppTheme.light,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Scaffold(body: ListView(children: [RequestActions(booking: booking)])),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _Admin implements AdminRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  // Loads the Arabic date names, which the draft is dated with.
  setUpAll(() => GlobalMaterialLocalizations.delegate.load(const Locale('ar')));

  group('the draft text', () {
    final terms = TenancyTerms.from(_booking(), listing: _listing, landlordName: 'Omar Hassan');

    for (final l in [_en, _ar]) {
      test('is three pages in ${l.localeName}, each saying it is a draft for a lawyer', () {
        final pages = tenancyPages(l, terms);
        expect(pages, hasLength(3));
        for (final page in pages) {
          expect(page, startsWith(l.tenancyDraftNotice));
        }
        expect(pages[0], contains(l.tenancyAgreementHeading));
        expect(pages[1], contains(l.tenancyChecklistHeading));
        expect(pages[2], contains(l.tenancyReceiptHeading));
        final whole = tenancyDocument(l, terms);
        expect(l.tenancyDraftNotice.allMatches(whole), hasLength(3));
        for (final value in [
          'Sara Adel',
          'Omar Hassan',
          'Nile View Flat',
          '12 Tahrir St',
          formatEgp(3500),
          formatEgp(4000),
          isoDateText(l, '2027-01-10'),
          isoDateText(l, '2027-10-10'),
          'No smoking',
        ]) {
          expect(whole, contains(value));
        }
        // The rent of the booking, not the listing's of today.
        expect(whole, isNot(contains(formatEgp(3600))));
      });
    }

    test('leaves a blank for what is not known, and never says that money was received', () {
      final bare = TenancyTerms.from(_booking());
      expect(tenancyPages(_en, bare)[0], contains(_en.tenancyDepositLine(tenancyBlank)));
      expect(tenancyPages(_en, bare)[0], contains(_en.tenancyLandlordLine(tenancyBlank)));
      expect(
        tenancyPages(_en, terms)[2],
        contains(_en.tenancyReceiptBody('Omar Hassan', 'Sara Adel', tenancyBlank, 'Nile View Flat', formatEgp(4000))),
      );
    });
  });

  testWidgets('an accepted move-in opens the draft in either language, to copy', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await _pump(tester, _booking());

    await tester.tap(find.text(_en.tenancyOpen));
    await tester.pumpAndSettle();
    expect(find.textContaining(_en.tenancyDraftNotice), findsNWidgets(3));
    expect(find.textContaining('Omar Hassan'), findsWidgets);

    await tester.tap(find.text(_en.languageToggleArabic));
    await tester.pumpAndSettle();
    expect(find.textContaining(_ar.tenancyDraftNotice), findsNWidgets(3));

    await tester.tap(find.text(_en.tenancyCopy));
    await tester.pump();
    expect(_ar.tenancyDraftNotice.allMatches(copied.single), hasLength(3));
    // The toast ends.
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('the draft fits a narrow screen with large text', (tester) async {
    await _pump(tester, _booking(), size: const Size(360, 740), textScale: 2);
    await tester.tap(find.text(_en.tenancyOpen));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a listing that cannot be read shows an error with a retry', (tester) async {
    final properties = _Properties()..fails = true;
    await _pump(tester, _booking(), properties: properties);
    await tester.tap(find.text(_en.tenancyOpen));
    await tester.pumpAndSettle();
    expect(find.text(_en.tenancyLoadFailed), findsOneWidget);

    properties.fails = false;
    await tester.tap(find.text(_en.commonRetry));
    await tester.pumpAndSettle();
    expect(find.textContaining(_en.tenancyDraftNotice), findsNWidgets(3));
  });

  testWidgets('a visit, or a request not accepted, offers no draft', (tester) async {
    for (final booking in [_booking(kind: BookingKind.visit), _booking(status: BookingStatus.pending)]) {
      await _pump(tester, booking);
      expect(find.text(_en.tenancyOpen), findsNothing);
      expect(find.text(_en.requestReport), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('a request is reported with its reason and a copy of what it says', (tester) async {
    final reports = _Reports();
    await _pump(tester, _booking(status: BookingStatus.rejected), reports: reports);

    await tester.tap(find.text(_en.requestReport));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_en.bookingReasonNoShow));
    await tester.pumpAndSettle();

    final report = reports.filed.single;
    expect((report.id, report.bookingId, report.reporterId, report.reportedId),
        ('b1__student-1', 'b1', 'student-1', 'landlord-1'));
    expect((report.reason, report.text, report.status), ('Did not show up', 'My notes', 'open'));
    expect(find.text(_en.requestReportSubmitted), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
  });
}
