// Logging out deletes what was never sent from the device, so it asks first when there is any.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

const _student = UserProfile(id: 'u1', name: 'Seun Daniel', email: 'seun@uni.edu', role: UserRole.student);

class _Auth extends FakeAuthRepository {
  _Auth() : super(uid: _student.id);

  bool unsent = false;
  int signOuts = 0;

  @override
  Future<bool> hasUnsentChanges() async => unsent;

  @override
  Future<void> signOut() async => signOuts++;
}

class _Notifications extends UnusedNotificationRepository {
  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) => Stream.value(const []);
}

Future<_Auth> _pump(WidgetTester tester, {required bool unsent}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = _Auth()..unsent = unsent;
  final users = FakeUserRepository(profile: _student);
  final services = fakeServices(auth: auth, users: users);
  final session = SessionCubit(auth: auth, users: users);
  final notifications = NotificationsCubit(session: session, notifications: _Notifications());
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
  await tester.pumpAndSettle();
  await tester.tap(find.text('Logout'));
  await tester.pumpAndSettle();
  return auth;
}

void main() {
  testWidgets('with everything sent, logging out does not ask', (tester) async {
    final auth = await _pump(tester, unsent: false);

    expect(auth.signOuts, 1);
    expect(find.text('Changes not sent yet'), findsNothing);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('with changes not sent, it asks first and cancelling stays signed in', (tester) async {
    final auth = await _pump(tester, unsent: true);

    expect(find.text('Changes not sent yet'), findsOneWidget);
    expect(auth.signOuts, 0);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(auth.signOuts, 0);
  });

  testWidgets('and logs out when confirmed', (tester) async {
    final auth = await _pump(tester, unsent: true);

    await tester.tap(find.text('Log out anyway'));
    await tester.pumpAndSettle();

    expect(auth.signOuts, 1);
    await tester.pump(const Duration(seconds: 4));
  });
}
