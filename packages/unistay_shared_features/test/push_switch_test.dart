import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

const _student = UserProfile(
  id: 'u1',
  name: 'Seun Daniel',
  email: 'seun@uni.edu',
  role: UserRole.student,
);

class _Notifications implements NotificationRepository {
  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Pumps the profile screen (its push row) for a verified student who wants push.
Future<void> _pump(WidgetTester tester, FakePushGateway push, FakeUserRepository users) async {
  final auth = FakeAuthRepository(uid: _student.id)..emailVerified = true;
  final services = UniStayServices(
    auth: auth,
    users: users,
    properties: FakePropertyRepository(),
    reviews: UnusedReviewRepository(),
    bookings: UnusedBookingRepository(),
    chat: UnusedChatRepository(),
    notifications: _Notifications(),
    reports: UnusedReportRepository(),
    admin: UnusedAdminRepository(),
    devices: FakeDeviceRepository(),
    push: push,
  );
  final session = SessionCubit(auth: auth, users: users, push: push);
  final notifications = NotificationsCubit(session: session, notifications: services.notifications);
  addTearDown(() async {
    await session.close();
    await notifications.close();
  });
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>.value(value: session),
          BlocProvider<SettingsCubit>(create: (_) => SettingsCubit()),
          BlocProvider<NotificationsCubit>.value(value: notifications),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: AppTheme.light,
          home: ProfileScreen(roleEntries: (_, __) => const []),
        ),
      ),
    ),
  );
  // Lets the session load the profile, and the push check finish.
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  await tester.pump();
  await tester.pump();
}

void main() {
  final pushLabel = lookupAppLocalizations(const Locale('en')).profilePushNotifications;

  testWidgets('a device that refuses notifications shows the push switch as Off', (tester) async {
    final push = FakePushGateway()..permissionBlocked = true;
    await _pump(tester, push, FakeUserRepository(profile: _student));

    // The push badge reads Off although the setting is on; no badge reads On.
    expect(find.text('ON'), findsNothing);
    expect(find.text('OFF'), findsWidgets);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('turning push on when the device refuses it keeps the stored setting and explains why',
      (tester) async {
    final push = FakePushGateway()..outcome = PushOutcome.denied;
    final users = FakeUserRepository(profile: _student.copyWith(pushEnabled: false));
    await _pump(tester, push, users);

    await tester.tap(find.text(pushLabel).first);
    await tester.pump();
    await tester.pump();

    final l = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l.pushBlocked), findsOneWidget);
    // The stored preference is not touched: it is the account's setting on all its devices.
    expect(users.saved, isEmpty);
    await tester.pump(const Duration(seconds: 6));
  });
}
