import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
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
  phone: '0100 000 0000',
  budget: 4200,
);

const _landlord = UserProfile(
  id: 'l1',
  name: 'Karim Mansour',
  email: 'karim@homes.test',
  role: UserRole.landlord,
  phone: '0122 000 0000',
);

/// Pumps the edit screen as a pushed route, so the screen's `context.pop()` has a page to return to.
Future<({FakeUserRepository users, FakePropertyRepository properties, FakeAuthRepository auth})> _pumpEdit(
  WidgetTester tester,
  UserProfile profile, {
  List<String> contactFailures = const [],
  bool failContactSync = false,
}) async {
  // Tall surface so the whole form (and its Save button) is built by the lazy ListView.
  tester.view.physicalSize = const Size(800, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  final auth = FakeAuthRepository(uid: profile.id);
  final users = FakeUserRepository(profile: profile);
  final properties = FakePropertyRepository()
    ..contactFailures = contactFailures
    ..failContactSync = failContactSync;
  final services = fakeServices(auth: auth, users: users, properties: properties);
  final session = SessionCubit(auth: auth, users: users);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, _) => Scaffold(
          body: Center(
            child: TextButton(onPressed: () => context.push('/edit'), child: const Text('open')),
          ),
        ),
      ),
      GoRoute(path: '/edit', builder: (_, __) => const EditProfileScreen()),
    ],
  );
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: BlocProvider<SessionCubit>.value(
        value: session,
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
theme: AppTheme.light, routerConfig: router),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return (users: users, properties: properties, auth: auth);
}

Future<void> _save(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Save Changes'));
  await tester.tap(find.text('Save Changes'));
  await tester.pump();
}

void main() {
  testWidgets('a landlord is told which listings still show the old contact details', (tester) async {
    await _pumpEdit(tester, _landlord, contactFailures: ['Old Flat', 'Garden Rooms']);

    await _save(tester);
    await tester.pumpAndSettle(const Duration(seconds: 4));

    expect(find.text('Some listings were not updated'), findsOneWidget);
    expect(find.textContaining('Old Flat, Garden Rooms'), findsOneWidget);
    // It stays until it is closed; then the screen is left as after any save.
    expect(find.byType(EditProfileScreen), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.byType(EditProfileScreen), findsNothing);
  });

  testWidgets('and told when the listings could not be reached at all', (tester) async {
    await _pumpEdit(tester, _landlord, failContactSync: true);

    await _save(tester);
    await tester.pumpAndSettle(const Duration(seconds: 4));

    expect(find.textContaining('your listings could not be updated'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  });

  testWidgets('a save that updates every listing says nothing more', (tester) async {
    final fakes = await _pumpEdit(tester, _landlord);

    await _save(tester);
    await tester.pumpAndSettle(const Duration(seconds: 4));

    expect(fakes.properties.contactSyncedFor, ['l1']);
    expect(find.text('Some listings were not updated'), findsNothing);
    expect(find.byType(EditProfileScreen), findsNothing);
  });

  testWidgets('rejects a one-letter name', (tester) async {
    final fakes = await _pumpEdit(tester, _student);

    await tester.enterText(find.byType(TextFormField).at(0), 'A');
    await _save(tester);

    expect(find.text('Please enter your full name (2 to 80 characters).'), findsOneWidget);
    expect(fakes.users.saved, isEmpty);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('rejects a budget outside 1,000 to 25,000 instead of clamping it', (tester) async {
    final fakes = await _pumpEdit(tester, _student);

    await tester.enterText(find.byType(TextFormField).at(2), '500');
    await _save(tester);

    expect(find.text('Monthly budget must be between EGP 1,000 and EGP 25,000.'), findsOneWidget);
    expect(fakes.users.saved, isEmpty);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('the budget may be left empty, which saves none', (tester) async {
    final fakes = await _pumpEdit(tester, _student);

    await tester.enterText(find.byType(TextFormField).at(2), '');
    await _save(tester);
    await tester.pumpAndSettle();

    expect(fakes.users.saved.single.budget, UserProfile.noBudget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('a student without a budget sees an empty field', (tester) async {
    await _pumpEdit(tester, _student.copyWith(budget: UserProfile.noBudget));

    expect(tester.widget<TextFormField>(find.byType(TextFormField).at(2)).controller!.text, isEmpty);
  });

  testWidgets('rejects a new password shorter than 6 characters', (tester) async {
    final fakes = await _pumpEdit(tester, _student);

    await tester.enterText(find.byType(TextFormField).at(3), '12345');
    await _save(tester);

    expect(find.text('Password must be at least 6 characters.'), findsOneWidget);
    expect(fakes.users.saved, isEmpty);
    expect(fakes.auth.passwordChanges, isEmpty);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('a valid student edit saves the profile and does not touch listings', (tester) async {
    final fakes = await _pumpEdit(tester, _student);
    expect(find.text('Preferred Roommate Gender'), findsOneWidget);
    expect(find.text('Preferred Property Type'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(1), '0111 222 3333');
    await _save(tester);
    await tester.pumpAndSettle();

    expect(fakes.users.saved, hasLength(1));
    expect(fakes.users.saved.single.phone, '0111 222 3333');
    expect(fakes.users.saved.single.preferredType, isNull);
    expect(fakes.properties.contactSyncedFor, isEmpty);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('a landlord edit syncs the contact onto their listings', (tester) async {
    final fakes = await _pumpEdit(tester, _landlord);

    // Landlords have no budget or preference fields, so the phone is the second field.
    expect(find.text('Preferred Roommate Gender'), findsNothing);
    await tester.enterText(find.byType(TextFormField).at(1), '0111 222 3333');
    await _save(tester);
    await tester.pumpAndSettle();

    expect(fakes.users.saved.single.phone, '0111 222 3333');
    expect(fakes.properties.contactSyncedFor, ['l1']);
    await tester.pump(const Duration(seconds: 4));
  });
}
