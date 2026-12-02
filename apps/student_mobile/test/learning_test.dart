// Learning recommendations in the app: what is kept for each account, the switch and the reset, and
// what the home screen counts.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_mobile/screens/home_screen.dart';
import 'package:student_mobile/state/learning_cubit.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:student_mobile/widgets/recommendations.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'deck_finders.dart';
import 'fakes.dart';

final _me = studentProfile.copyWith(university: '6th of October University', budget: 5000);

/// `l1` to `l8`, each farther from the campus than the one before.
final _listings = [
  for (var i = 1; i <= 8; i++)
    Property.fromMap('l$i', {
      ...sampleListing(id: 'l$i', title: 'Flat $i', landlordId: 'landlord-$i').toMap(),
      'distanceKm': i * 0.5,
    }),
];

class _Notifications implements NotificationRepository {
  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 40));

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _App {
  _App() {
    services = buildServices(
        auth: auth, users: FakeUserRepository(profile: _me), properties: FakePropertyRepository(listings: _listings));
    session = SessionCubit(auth: auth, users: services.users, local: services.local);
    feed = HomeFeedCubit(session: session, properties: services.properties);
  }

  final auth = FakeAuthRepository();
  late final UniStayServices services;
  late final SessionCubit session;
  late final HomeFeedCubit feed;
  DateTime now = DateTime(2026, 11, 1, 12);

  LearningCubit learning() => LearningCubit(
        session: session,
        local: services.local,
        properties: services.properties,
        feed: feed,
        clock: () => now,
      );

  Future<void> close() async {
    await feed.close();
    await session.close();
  }
}

/// Opens the five nearest listings, enough for what is learned to take effect.
Future<void> _openNearest(LearningCubit cubit) async {
  for (var i = 1; i <= LearnedWeights.minimumActions; i++) {
    await cubit.record(LearnedAction.opened, 'l$i');
  }
}

double _distance(LearningCubit cubit) => cubit.state.weights[RecommendationFactor.distance];

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('what is learned', () {
    late _App app;
    late LearningCubit cubit;

    setUp(() async {
      app = _App();
      cubit = app.learning();
      app.auth.emitUid(_me.id);
      await _settle();
    });

    tearDown(() async {
      await cubit.close();
      await app.close();
    });

    test('moves after enough actions, counting each action on a listing once', () async {
      for (var i = 0; i < 10; i++) {
        await cubit.record(LearnedAction.opened, 'l1');
      }
      expect(cubit.state.weights.actions, 1);
      expect(_distance(cubit), 1);

      await _openNearest(cubit);
      expect(cubit.state.weights.actions, LearnedWeights.minimumActions);
      expect(_distance(cubit), greaterThan(1));
    });

    test('is kept for the account on this device', () async {
      await _openNearest(cubit);
      final again = app.learning();
      addTearDown(again.close);
      await _settle();
      expect(_distance(again), _distance(cubit));
      await again.record(LearnedAction.opened, 'l1');
      expect(again.state.weights.actions, LearnedWeights.minimumActions);
    });

    test('is erased at sign out, the switch included', () async {
      await _openNearest(cubit);
      await cubit.setEnabled(false);
      app.auth.emitUid(null);
      await _settle();

      expect(cubit.state.enabled, isTrue);
      expect(cubit.state.weights.isEmpty, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys().where((k) => k.contains(LocalStore.learning)), isEmpty);

      await cubit.record(LearnedAction.opened, 'l1');
      app.auth.emitUid(_me.id);
      await _settle();
      expect(cubit.state.weights.isEmpty, isTrue);
    });

    test('stops while switched off, which is remembered', () async {
      await _openNearest(cubit);
      await cubit.setEnabled(false);
      expect(cubit.state.ranking, isNull);
      await cubit.record(LearnedAction.requested, 'l8');
      await cubit.shown([_listings.last]);
      expect(cubit.state.weights.actions, LearnedWeights.minimumActions);

      final again = app.learning();
      addTearDown(again.close);
      await _settle();
      expect(again.state.enabled, isFalse);
      await again.setEnabled(true);
      expect(again.state.ranking!.actions, LearnedWeights.minimumActions);
    });

    test('is forgotten on reset', () async {
      await _openNearest(cubit);
      await cubit.reset();
      expect(cubit.state.weights.isEmpty, isTrue);
      final again = app.learning();
      addTearDown(again.close);
      await _settle();
      expect(again.state.weights.isEmpty, isTrue);
    });

    test('"Not interested" can be taken back', () async {
      await _openNearest(cubit);
      final before = cubit.state.weights;
      final lesson = cubit.dismiss('l8');
      // Waits its turn; there is nothing to put back yet.
      await cubit.reapply(lesson);
      final after = cubit.state.weights;
      expect(after.logs, isNot(before.logs));

      await cubit.takeBack(lesson);
      expect(cubit.state.weights.logs, before.logs);
      expect(cubit.state.weights.actions, LearnedWeights.minimumActions);

      await cubit.reapply(lesson);
      expect(cubit.state.weights.logs, after.logs);
      expect(cubit.state.weights.actions, after.actions);
    });

    test('taking back "Not interested" leaves what there would be without it, whatever came after', () async {
      await _openNearest(cubit);
      await cubit.record(LearnedAction.saved, 'l7');
      final without = cubit.state.weights;

      // The same again with the refusal in between, taken back at the end.
      await cubit.reset();
      await _openNearest(cubit);
      final lesson = cubit.dismiss('l8');
      await cubit.record(LearnedAction.saved, 'l7');
      expect(cubit.state.weights.logs, isNot(without.logs));
      await cubit.takeBack(lesson);

      expect(cubit.state.weights.logs, without.logs);
      expect(cubit.state.weights.actions, without.actions);
    });

    test('a refusal that taught nothing takes nothing back, and a reset forgets what could be', () async {
      await _openNearest(cubit);
      final first = cubit.dismiss('l8');
      final again = cubit.dismiss('l8');
      await cubit.reapply(again);
      final once = cubit.state.weights;
      await cubit.takeBack(again);
      expect(cubit.state.weights.logs, once.logs);

      await cubit.reset();
      await cubit.takeBack(first);
      await cubit.reapply(first);
      expect(cubit.state.weights.isEmpty, isTrue);
    });

    test('a listing passed over on several days counts as skipped, one that was opened does not', () async {
      await _openNearest(cubit);
      final before = cubit.state.weights;
      for (var day = 1; day < LearningCubit.daysBeforeSkip; day++) {
        app.now = DateTime(2026, 11, day, 12);
        // Seen twice that day, which counts once.
        await cubit.shown([_listings.first, _listings.last]);
        await cubit.shown([_listings.first, _listings.last]);
      }
      expect(cubit.state.weights.logs, before.logs);

      app.now = DateTime(2026, 11, LearningCubit.daysBeforeSkip, 12);
      await cubit.shown([_listings.first]);
      expect(cubit.state.weights.logs, before.logs, reason: 'it was opened');
      await cubit.shown([_listings.last]);
      expect(cubit.state.weights.logs, isNot(before.logs));
      expect(cubit.state.weights.actions, before.actions);
    });
  });

  testWidgets('the home screen counts what it shows, and "Why these?" switches learning off and resets it',
      (tester) async {
    tester.view.physicalSize = const Size(360, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The test font is far wider than the app's.
    tester.platformDispatcher.textScaleFactorTestValue = 0.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final app = _App();
    final cubit = app.learning();
    addTearDown(() async {
      await cubit.close();
      await app.close();
    });
    app.auth.emitUid(_me.id);
    final l = lookupAppLocalizations(const Locale('en'));
    await tester.pumpWidget(
      RepositoryProvider<UniStayServices>.value(
        value: app.services,
        child: MultiBlocProvider(
          providers: [
            BlocProvider<SessionCubit>.value(value: app.session),
            BlocProvider<SearchCubit>(create: (_) => SearchCubit()),
            BlocProvider<HomeFeedCubit>.value(value: app.feed),
            BlocProvider<LearningCubit>.value(value: cubit),
            BlocProvider<NotInterestedCubit>(create: (_) => NotInterestedCubit()),
            BlocProvider(create: (_) => BlockedCubit(session: app.session, chat: app.services.chat)),
            BlocProvider(create: (_) => NotificationsCubit(session: app.session, notifications: _Notifications())),
            BlocProvider(create: (_) => StudentBookingsCubit(session: app.session, bookings: app.services.bookings)),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: AppTheme.light,
            home: const HomeScreen(),
          ),
        ),
      ),
    );
    await _frames(tester);
    expect(frontCard, findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('v1/${_me.id}/${LocalStore.learning}'), contains('shown'));

    // "Not interested" is learned from, and Undo takes that back.
    await tester.tap(refuseButton);
    await _frames(tester);
    expect(cubit.state.weights.actions, 1);
    await tester.tap(undoButton);
    await _frames(tester);
    expect(cubit.state.weights.actions, 0);

    await tester.tap(refuseButton);
    await _frames(tester);
    await tester.tap(find.text(l.recWhy));
    await tester.pumpAndSettle();
    expect(find.text(l.recLearnDevice), findsOneWidget);

    await tester.ensureVisible(find.text(l.recLearnReset));
    await tester.tap(find.text(l.recLearnReset));
    await tester.pumpAndSettle();
    expect(cubit.state.weights.isEmpty, isTrue);

    await tester.ensureVisible(find.byType(SwitchListTile));
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(cubit.state.enabled, isFalse);
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isFalse);
    expect(tester.takeException(), isNull);
  });

  for (final locale in const [Locale('en'), Locale('ar')]) {
    testWidgets('the learning settings fit large text (${locale.languageCode})', (tester) async {
      tester.view.physicalSize = const Size(360, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final cubit = LearningCubit();
      addTearDown(cubit.close);
      await tester.pumpWidget(
        BlocProvider<LearningCubit>.value(
          value: cubit,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: locale,
            theme: AppTheme.light,
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(onPressed: () => showWhyRecommended(context), child: const Text('open')),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(lookupAppLocalizations(locale).recLearnReset));
      await tester.pumpAndSettle();
      expect(find.byType(SwitchListTile), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
