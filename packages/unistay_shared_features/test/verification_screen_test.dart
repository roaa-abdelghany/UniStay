// The Verification screen, the Profile row that opens it, and the banner shown while approval is
// required.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

const _student = UserProfile(id: 'u1', name: 'Seun Daniel', email: 'seun@uni.edu', role: UserRole.student);
const _landlord = UserProfile(id: 'u1', name: 'Hana Adel', email: 'hana@uni.edu', role: UserRole.landlord);

final _l = lookupAppLocalizations(const Locale('en'));

final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

Verification _record(VerificationStatus status, {String note = ''}) =>
    Verification(userId: 'u1', role: UserRole.student, status: status, note: note);

class _Verifications implements VerificationRepository {
  _Verifications({this.enforced = false, this.record});

  bool enforced;
  Verification? record;
  final uploads = <String>[];
  final submitted = <Verification>[];
  final _records = StreamController<Verification?>.broadcast();
  final _switch = StreamController<bool>.broadcast();

  /// How many reads of the record are still to fail.
  int failures = 0;

  void decide(Verification? next) => _records.add(record = next);
  void enforce(bool next) => _switch.add(enforced = next);

  @override
  Stream<Verification?> watch(String userId) async* {
    if (failures > 0) {
      failures--;
      throw StateError('unavailable');
    }
    yield record;
    yield* _records.stream;
  }

  @override
  Stream<bool> watchEnforced() async* {
    yield enforced;
    yield* _switch.stream;
  }

  @override
  Future<String> uploadDocument({required String userId, required String fileName, required List<int> bytes}) async {
    final path = 'verification_docs/$userId/$fileName';
    uploads.add(path);
    return path;
  }

  @override
  Future<void> submit(Verification verification) async {
    submitted.add(verification);
    decide(verification);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Chat extends UnusedChatRepository {
  @override
  Stream<List<BlockedUser>> watchBlocked(String uid) => Stream.value(const []);
}

class _Notifications extends UnusedNotificationRepository {
  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) => Stream.value(const []);
}

Future<void> _settle(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

/// A signed-in user in a router with the Profile, Verification and a tabbed home screen.
Future<void> _pump(
  WidgetTester tester,
  _Verifications verifications, {
  UserProfile me = _student,
  String at = SharedRoutes.verification,
  List<PickedDocument> Function()? picks,
  Locale? locale,
}) async {
  tester.view.physicalSize = const Size(400, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final auth = FakeAuthRepository(uid: me.id);
  final services = UniStayServices(
    auth: auth,
    users: FakeUserRepository(profile: me),
    properties: FakePropertyRepository(),
    reviews: UnusedReviewRepository(),
    bookings: UnusedBookingRepository(),
    chat: _Chat(),
    notifications: _Notifications(),
    reports: UnusedReportRepository(),
    admin: UnusedAdminRepository(),
    devices: FakeDeviceRepository(),
    push: FakePushGateway(),
    verifications: verifications,
  );
  final session = SessionCubit(auth: auth, users: services.users);
  final router = GoRouter(
    initialLocation: at,
    routes: [
      GoRoute(path: SharedRoutes.profile, builder: (_, __) => ProfileScreen(roleEntries: (_, __) => const [])),
      GoRoute(
        path: SharedRoutes.verification,
        builder: (_, __) => VerificationScreen(
          picker: () async => picks?.call() ?? [(name: 'IMG_1.png', bytes: _png)],
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, __, shell) => NavShell(
          navigationShell: shell,
          items: [NavItem(icon: Icons.home_outlined, label: (l) => l.navHome)],
        ),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/home', builder: (_, __) => const Text('home tab'))]),
        ],
      ),
    ],
  );
  addTearDown(() async {
    router.dispose();
    await session.close();
  });
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>.value(value: session),
          BlocProvider(create: (_) => SettingsCubit()),
          BlocProvider(create: (_) => NotificationsCubit(session: session, notifications: services.notifications)),
          BlocProvider(create: (_) => BlockedCubit(session: session, chat: services.chat)),
          BlocProvider(create: (_) => VerificationCubit(session: session, verifications: verifications)),
        ],
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          theme: AppTheme.light,
          routerConfig: router,
        ),
      ),
    ),
  );
  await _settle(tester);
}

Finder _addIn(VerificationDocumentKind kind) =>
    find.descendant(of: find.byKey(ValueKey(kind)), matching: find.text(_l.verificationAddPhoto));

bool _canSend(WidgetTester tester) =>
    tester.widget<PrimaryButton>(find.widgetWithText(PrimaryButton, _l.verificationSubmit)).onPressed != null;

void main() {
  testWidgets('a student chooses a photo, sends it, and then waits', (tester) async {
    final repository = _Verifications();
    await _pump(tester, repository);

    expect(find.text(_l.verificationStatusNone), findsOneWidget);
    expect(find.text(_l.verificationPrivacyBody), findsOneWidget);
    expect(find.text(_l.documentNationalId), findsNothing);
    expect(_canSend(tester), isFalse);

    await tester.tap(_addIn(VerificationDocumentKind.studentId));
    await _settle(tester);
    expect(_canSend(tester), isTrue);
    await tester.tap(find.text(_l.verificationSubmit));
    await _settle(tester);

    final sent = repository.submitted.single;
    expect(sent.status, VerificationStatus.pending);
    expect(sent.fullName, 'Seun Daniel');
    expect(sent.role, UserRole.student);
    expect(sent.documents, repository.uploads);
    expect(sent.documents.single, startsWith('verification_docs/u1/student-id-'));
    expect(find.text(_l.verificationSubmitted), findsOneWidget);
    expect(find.text(_l.verificationStatusPending), findsOneWidget);
    expect(find.text(_l.verificationSubmit), findsNothing);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('a record that cannot be read can be tried again', (tester) async {
    final repository = _Verifications(record: _record(VerificationStatus.pending))..failures = 2;
    await _pump(tester, repository);
    expect(find.text(_l.verificationLoadFailed), findsOneWidget);

    // Still failing: the button stays.
    await tester.tap(find.text(_l.commonRetry));
    await _settle(tester);
    expect(find.text(_l.verificationLoadFailed), findsOneWidget);

    await tester.tap(find.text(_l.commonRetry));
    await _settle(tester);
    expect(find.text(_l.verificationLoadFailed), findsNothing);
    expect(find.text(_l.verificationStatusPending), findsOneWidget);
  });

  testWidgets('a landlord needs both documents, and can take a photo out again', (tester) async {
    final repository = _Verifications();
    await _pump(tester, repository, me: _landlord);

    await tester.tap(_addIn(VerificationDocumentKind.nationalId));
    await _settle(tester);
    expect(_canSend(tester), isFalse);
    await tester.tap(_addIn(VerificationDocumentKind.rightToRent));
    await _settle(tester);
    expect(_canSend(tester), isTrue);
    expect(find.text(_l.verificationPhotoCount(2, 4)), findsOneWidget);

    await tester.tap(find.byTooltip(_l.verificationRemovePhoto).last);
    await _settle(tester);
    expect(_canSend(tester), isFalse);
    expect(repository.uploads, isEmpty);
  });

  testWidgets('no more than four photos are taken', (tester) async {
    await _pump(tester, _Verifications(),
        picks: () => List.generate(6, (i) => (name: '$i.jpg', bytes: _png)));

    await tester.tap(_addIn(VerificationDocumentKind.enrolment));
    await _settle(tester);

    expect(find.byTooltip(_l.verificationRemovePhoto), findsNWidgets(4));
    await tester.tap(_addIn(VerificationDocumentKind.studentId));
    await _settle(tester);
    expect(find.byTooltip(_l.verificationRemovePhoto), findsNWidgets(4));
  });

  testWidgets('a file that is not an image, or too large, is not taken', (tester) async {
    var picked = (name: 'scan.pdf', bytes: _png);
    await _pump(tester, _Verifications(), picks: () => [picked]);

    await tester.tap(_addIn(VerificationDocumentKind.studentId));
    await _settle(tester);
    expect(find.text(_l.failurePhotoType), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));

    picked = (name: 'huge.jpg', bytes: Uint8List(Verification.maxDocumentBytes));
    await tester.tap(_addIn(VerificationDocumentKind.studentId));
    await _settle(tester);
    expect(find.text(_l.failurePhotoTooLarge), findsOneWidget);
    expect(find.byTooltip(_l.verificationRemovePhoto), findsNothing);
    await tester.pump(const Duration(seconds: 6));
  });

  for (final status in VerificationStatus.values.where((s) => s != VerificationStatus.none)) {
    testWidgets('status ${status.value}: ${status.canSubmit ? 'asks for documents again' : 'offers no form'}',
        (tester) async {
      await _pump(tester, _Verifications(record: _record(status, note: 'The photo is blurred.')));

      expect(find.text(status.localized(_l)), findsOneWidget);
      expect(find.text(verificationStatusText(_l, status)), findsOneWidget);
      expect(find.text(_l.verificationAdminNote('The photo is blurred.')), findsOneWidget);
      expect(find.text(_l.verificationSubmit), status.canSubmit ? findsOneWidget : findsNothing);
      expect(find.text(_l.verificationAddPhoto), status.canSubmit ? findsWidgets : findsNothing);
    });
  }

  group('an approval that ends', () {
    const day = Duration.millisecondsPerDay;
    // Noon in UTC, so the day is the same one in Cairo.
    final past = DateTime.utc(2025, 9, 30, 21).millisecondsSinceEpoch;
    final future = DateTime.utc(2096, 9, 30, 21).millisecondsSinceEpoch;
    Verification dated(VerificationStatus status, int end, {List<String> documents = const ['National ID']}) {
      final now = DateTime.now().millisecondsSinceEpoch;
      return Verification(
        userId: 'u1',
        role: UserRole.student,
        status: status,
        documents: documents,
        submittedAt: now - 40 * day,
        reviewedAt: now - 39 * day,
        expiresAt: end,
      );
    }

    testWidgets('shows the date it ends', (tester) async {
      await _pump(tester, _Verifications(record: dated(VerificationStatus.approved, future)));

      expect(find.text(_l.verificationStatusApproved), findsOneWidget);
      expect(find.text(_l.verificationValidUntil(cairoDateText(_l, future))), findsOneWidget);
      expect(cairoDateText(_l, future), contains('10/1/2096'));
      expect(find.text(_l.verificationSubmit), findsNothing);
      expect(find.text(_l.verificationDocumentsDeleted), findsNothing);
    });

    testWidgets('once expired, shows when and takes new documents', (tester) async {
      final repository = _Verifications(record: dated(VerificationStatus.expired, past));
      await _pump(tester, repository);

      expect(find.text(VerificationStatus.expired.localized(_l)), findsOneWidget);
      expect(find.text(_l.verificationStatusExpired), findsOneWidget);
      expect(find.text(_l.verificationExpiredOn(cairoDateText(_l, past))), findsOneWidget);

      await tester.tap(_addIn(VerificationDocumentKind.studentId));
      await _settle(tester);
      await tester.tap(find.text(_l.verificationSubmit));
      await _settle(tester);
      final sent = repository.submitted.single;
      expect(sent.status, VerificationStatus.pending);
      expect(sent.toMap().containsKey('expiresAt'), isFalse);
      expect(find.text(_l.verificationExpiredOn(cairoDateText(_l, past))), findsNothing);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('past its end and not marked yet, counts as expired and waits to take documents', (tester) async {
      final repository = _Verifications(enforced: true, record: dated(VerificationStatus.approved, past));
      await _pump(tester, repository);

      expect(find.text(VerificationStatus.expired.localized(_l)), findsOneWidget);
      expect(find.text(_l.verificationStatusLapsed), findsOneWidget);
      expect(find.text(_l.verificationStatusApproved), findsNothing);
      expect(find.text(_l.verificationExpiredOn(cairoDateText(_l, past))), findsOneWidget);
      expect(find.text(_l.verificationSubmit), findsNothing);

      // The daily job marks it, and the form appears.
      repository.decide(dated(VerificationStatus.expired, past));
      await _settle(tester);
      expect(find.text(_l.verificationStatusExpired), findsOneWidget);
      expect(find.text(_l.verificationSubmit), findsOneWidget);
    });

    testWidgets('the banner shows for a lapsed approval and for an expired one', (tester) async {
      final repository = _Verifications(enforced: true, record: dated(VerificationStatus.approved, future));
      await _pump(tester, repository, at: '/home');
      expect(find.text(_l.verificationBannerStudent), findsNothing);

      repository.decide(dated(VerificationStatus.approved, past));
      await _settle(tester);
      expect(find.text(_l.verificationBannerStudent), findsOneWidget);
      expect(find.text(_l.verificationStatusLapsed), findsOneWidget);

      repository.decide(dated(VerificationStatus.expired, past));
      await _settle(tester);
      expect(find.text(_l.verificationBannerStudent), findsOneWidget);
      expect(find.text(_l.verificationStatusExpired), findsOneWidget);
    });

    testWidgets('says the documents were deleted once none are left', (tester) async {
      final repository = _Verifications(record: dated(VerificationStatus.approved, future, documents: const []));
      await _pump(tester, repository);

      expect(find.text(_l.verificationDocumentsDeleted), findsOneWidget);
    });

    testWidgets('in Arabic', (tester) async {
      final ar = lookupAppLocalizations(const Locale('ar'));
      await _pump(tester, _Verifications(record: dated(VerificationStatus.expired, past, documents: const [])),
          locale: const Locale('ar'));

      expect(find.text(ar.verificationStatusExpired), findsOneWidget);
      expect(find.text(ar.verificationExpiredOn(cairoDateText(ar, past))), findsOneWidget);
      expect(find.text(ar.verificationDocumentsDeleted), findsOneWidget);
      expect(find.text(ar.verificationPrivacyBody), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('reads right to left in Arabic', (tester) async {
    final ar = lookupAppLocalizations(const Locale('ar'));
    await _pump(tester, _Verifications(), me: _landlord, locale: const Locale('ar'));

    expect(find.text(ar.verificationPrivacyBody), findsOneWidget);
    expect(find.text(ar.documentRightToRent), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Profile shows the status and opens the screen', (tester) async {
    await _pump(tester, _Verifications(record: _record(VerificationStatus.pending)), at: SharedRoutes.profile);

    expect(find.text(VerificationStatus.pending.localized(_l)), findsOneWidget);
    await tester.tap(find.text(_l.verificationTitle));
    await _settle(tester);

    expect(find.byType(VerificationScreen), findsOneWidget);
  });

  testWidgets('the banner shows only while approval is required and missing', (tester) async {
    final repository = _Verifications();
    await _pump(tester, repository, at: '/home');
    expect(find.text(_l.verificationBannerStudent), findsNothing);

    repository.enforce(true);
    await _settle(tester);
    expect(find.text(_l.verificationBannerStudent), findsOneWidget);
    expect(find.text(_l.verificationStatusNone), findsOneWidget);
    expect(find.text('home tab'), findsOneWidget);

    repository.decide(_record(VerificationStatus.rejected));
    await _settle(tester);
    expect(find.text(_l.verificationStatusRejected), findsOneWidget);

    repository.decide(_record(VerificationStatus.approved));
    await _settle(tester);
    expect(find.text(_l.verificationBannerStudent), findsNothing);

    repository.decide(_record(VerificationStatus.revoked));
    await _settle(tester);
    expect(find.text(_l.verificationStatusRevoked), findsOneWidget);

    repository.enforce(false);
    await _settle(tester);
    expect(find.text(_l.verificationBannerStudent), findsNothing);
  });

  testWidgets('a landlord is told what is held back, and the banner leads to the screen', (tester) async {
    await _pump(tester, _Verifications(enforced: true), me: _landlord, at: '/home');

    expect(find.text(_l.verificationBannerLandlord), findsOneWidget);
    await tester.tap(find.text(_l.verificationBannerOpen));
    await _settle(tester);
    expect(find.byType(VerificationScreen), findsOneWidget);
  });
}
