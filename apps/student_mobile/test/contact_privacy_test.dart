// The landlord's phone number: the details page offers Call only when the student may read it,
// which is after an accepted visit, and says so otherwise.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_mobile/screens/property_details_screen.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

final _l = lookupAppLocalizations(const Locale('en'));

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 400));
  }
}

/// Answers a request for the landlord's address with [address], or fails.
class _Contacts implements LandlordContactRepository {
  _Contacts({this.address, this.fails = false});

  final String? address;
  final bool fails;
  final asked = <String>[];

  @override
  Future<String?> email(String propertyId) async {
    asked.add(propertyId);
    if (fails) throw StateError('offline');
    return address;
  }
}

Future<void> _pump(WidgetTester tester, FakePropertyRepository properties,
    {List<BlockedUser> blocked = const [], Locale? locale, LandlordContactRepository? contacts}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final services = buildServices(
    users: FakeUserRepository(profile: studentProfile),
    properties: properties,
    chat: FakeChatRepository(blocked: blocked),
    landlordContact: contacts,
  );
  final auth = services.auth as FakeAuthRepository;
  final session = SessionCubit(auth: auth, users: services.users);
  final compare = CompareCubit();
  addTearDown(() async {
    await session.close();
    await compare.close();
  });
  auth.emitUid(studentProfile.id);
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>.value(value: session),
          BlocProvider<CompareCubit>.value(value: compare),
          BlocProvider(create: (_) => BlockedCubit(session: session, chat: services.chat)),
          BlocProvider(create: (_) => StudentBookingsCubit(session: session, bookings: services.bookings)),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          home: const PropertyDetailsScreen(propertyId: 'listing-1'),
        ),
      ),
    ),
  );
  await _settle(tester);
}

void main() {
  testWidgets('without an accepted visit there is no Call, and the page says when the phone appears',
      (tester) async {
    // A number left on an older listing document is not offered either.
    final old = Property.fromMap('listing-1', {...sampleListing().toMap(), 'landlordPhone': '0100000009'});
    final properties = FakePropertyRepository(listings: [old]);
    await _pump(tester, properties);

    expect(properties.phoneAsked, [('listing-1', studentProfile.id)]);
    expect(find.byIcon(Icons.call_outlined), findsNothing);
    expect(find.text(_l.detailPhoneAfterVisit), findsOneWidget);
    expect(find.text(_l.propertyMessage), findsOneWidget);
  });

  testWidgets('with a readable phone Call is offered', (tester) async {
    await _pump(tester,
        FakePropertyRepository(listings: [sampleListing()], phones: const {'listing-1': '0100000001'}));

    expect(find.byIcon(Icons.call_outlined), findsOneWidget);
    expect(find.text(_l.detailPhoneAfterVisit), findsNothing);
  });

  testWidgets('Call appears once a visit is accepted while the page is open', (tester) async {
    final changes = StreamController<String?>();
    addTearDown(changes.close);
    await _pump(tester, FakePropertyRepository(listings: [sampleListing()], phoneChanges: changes.stream));
    expect(find.byIcon(Icons.call_outlined), findsNothing);

    changes.add('0100000001');
    await _settle(tester);

    expect(find.byIcon(Icons.call_outlined), findsOneWidget);
    expect(find.text(_l.detailPhoneAfterVisit), findsNothing);
  });

  testWidgets('a landlord without a number: Call says there is none', (tester) async {
    await _pump(tester, FakePropertyRepository(listings: [sampleListing()], phones: const {'listing-1': ''}));

    await tester.tap(find.byIcon(Icons.call_outlined));
    await _settle(tester);

    expect(find.text(_l.detailNoPhone), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await _settle(tester);
  });

  testWidgets('a blocked landlord shows neither Call nor the note', (tester) async {
    await _pump(
      tester,
      FakePropertyRepository(listings: [sampleListing()], phones: const {'listing-1': '0100000001'}),
      blocked: const [BlockedUser(id: 'landlord-1', name: 'Landlord', createdAt: 1)],
    );

    expect(find.byIcon(Icons.call_outlined), findsNothing);
    expect(find.text(_l.detailPhoneAfterVisit), findsNothing);
  });

  group('the three ways to reach the landlord', () {
    final chat = find.byKey(const Key('contact-chat'));
    final email = find.byKey(const Key('contact-email'));
    final call = find.byKey(const Key('contact-call'));

    Future<void> tapAndWait(WidgetTester tester, Finder finder) async {
      await tester.tap(finder);
      await _settle(tester);
    }

    /// Lets the message at the bottom go away.
    Future<void> clear(WidgetTester tester) async {
      await tester.pump(const Duration(seconds: 6));
      await _settle(tester);
    }

    testWidgets('are all offered, with email and call locked before an accepted visit', (tester) async {
      final contacts = _Contacts();
      await _pump(tester, FakePropertyRepository(listings: [sampleListing()]), contacts: contacts);

      expect([chat, email, call].map((f) => f.evaluate().length), [1, 1, 1]);
      expect(find.descendant(of: email, matching: find.byIcon(Icons.lock_outline_rounded)), findsOneWidget);
      expect(find.descendant(of: call, matching: find.byIcon(Icons.phone_locked_outlined)), findsOneWidget);
      expect(contacts.asked, isEmpty, reason: 'nothing is asked until the student does');

      await tapAndWait(tester, call);
      expect(find.text(_l.contactLocked), findsOneWidget);
      await clear(tester);

      await tapAndWait(tester, email);
      expect(contacts.asked, ['listing-1']);
      expect(find.text(_l.contactLocked), findsOneWidget);
      await clear(tester);
    });

    testWidgets('open up after an accepted visit', (tester) async {
      await _pump(tester,
          FakePropertyRepository(listings: [sampleListing()], phones: const {'listing-1': '0100000001'}),
          contacts: _Contacts(address: ''));

      expect(find.descendant(of: email, matching: find.byIcon(Icons.mail_outline_rounded)), findsOneWidget);
      expect(find.descendant(of: call, matching: find.byIcon(Icons.call_outlined)), findsOneWidget);
      await tapAndWait(tester, email);
      expect(find.text(_l.contactNoEmail), findsOneWidget);
      await clear(tester);
    });

    testWidgets('say when the address cannot be loaded', (tester) async {
      await _pump(tester, FakePropertyRepository(listings: [sampleListing()]), contacts: _Contacts(fails: true));

      await tapAndWait(tester, email);
      expect(find.text(_l.contactEmailFailed), findsOneWidget);
      await clear(tester);
    });

    testWidgets('are not offered for a blocked landlord', (tester) async {
      await _pump(
        tester,
        FakePropertyRepository(listings: [sampleListing()]),
        blocked: const [BlockedUser(id: 'landlord-1', name: 'Landlord', createdAt: 1)],
        contacts: _Contacts(),
      );

      expect([chat, email, call].map((f) => f.evaluate().length), [0, 0, 0]);
    });
  });

  testWidgets('the note is shown in Arabic', (tester) async {
    await _pump(tester, FakePropertyRepository(listings: [sampleListing()]), locale: const Locale('ar'));

    expect(find.text(lookupAppLocalizations(const Locale('ar')).detailPhoneAfterVisit), findsOneWidget);
  });
}
