// The swipeable deck of recommendations on the home screen: swipes, the buttons and keys, undo and
// redo, what is learned from a refusal, and that it stays out of the way of scrolling and tapping.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_mobile/screens/home_screen.dart';
import 'package:student_mobile/state/learning_cubit.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:student_mobile/widgets/recommendation_deck.dart';
import 'package:student_mobile/widgets/recommendations.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'deck_finders.dart';
import 'fakes.dart';

final _l = lookupAppLocalizations(const Locale('en'));
final _me = studentProfile.copyWith(university: '6th of October University', budget: 5000);

/// `l1` to `l[count]`, titled `Flat 1` onwards, each farther from the campus than the one before.
List<Property> _listings(int count) => [
      for (var i = 1; i <= count; i++)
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

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

typedef _App = ({
  NotInterestedCubit hidden,
  LearningCubit? learning,
  HomeFeedCubit feed,
  FakeAuthRepository auth,
  LocalStore local,
});

Future<_App> _open(
  WidgetTester tester, {
  int count = 6,
  Size size = const Size(420, 1400),
  Locale locale = const Locale('en'),
  ThemeData? theme,
  double textScale = 0.7,
  bool reduceMotion = false,
  bool learns = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  if (reduceMotion) {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
  final auth = FakeAuthRepository();
  final users = FakeUserRepository(profile: _me);
  final services =
      buildServices(auth: auth, users: users, properties: FakePropertyRepository(listings: _listings(count)));
  final session = SessionCubit(auth: auth, users: users);
  final search = SearchCubit();
  final feed = HomeFeedCubit(session: session, properties: services.properties, search: search);
  final hidden = NotInterestedCubit(session: session, local: services.local);
  final learning = learns
      ? LearningCubit(session: session, local: services.local, properties: services.properties, feed: feed)
      : null;
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => const HomeScreen()),
    GoRoute(path: '/property/:id', builder: (_, s) => Scaffold(body: Text('page ${s.pathParameters['id']}'))),
  ]);
  addTearDown(() async {
    router.dispose();
    await learning?.close();
    await hidden.close();
    await feed.close();
    await search.close();
    await session.close();
  });
  auth.emitUid(_me.id);
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>.value(value: session),
          BlocProvider<SearchCubit>.value(value: search),
          BlocProvider<HomeFeedCubit>.value(value: feed),
          BlocProvider<NotInterestedCubit>.value(value: hidden),
          if (learning != null) BlocProvider<LearningCubit>.value(value: learning),
          BlocProvider(create: (_) => BlockedCubit(session: session, chat: services.chat)),
          BlocProvider(create: (_) => NotificationsCubit(session: session, notifications: _Notifications())),
          BlocProvider(create: (_) => StudentBookingsCubit(session: session, bookings: services.bookings)),
        ],
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          theme: theme ?? AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          routerConfig: router,
        ),
      ),
    ),
  );
  await _frames(tester);
  return (hidden: hidden, learning: learning, feed: feed, auth: auth, local: services.local);
}

/// The card of `Flat [i]`, wherever it is in the deck.
Finder _card(int i) =>
    find.byWidgetPredicate((w) => w is RecommendationCard && w.pick.property.id == 'l$i');

/// Whether the button found can be pressed.
bool _enabled(WidgetTester tester, Finder button) =>
    tester.widget<InkWell>(find.descendant(of: button, matching: find.byType(InkWell))).onTap != null;

Future<void> _press(WidgetTester tester, Finder button) async {
  await tester.tap(button);
  await _frames(tester);
}

Future<void> _swipe(WidgetTester tester, double dx) async {
  await tester.drag(frontCard, Offset(dx, 0));
  await _frames(tester);
}

/// A press that moves by [moves], one after the other, and is not yet let go.
Future<TestGesture> _hold(WidgetTester tester, List<double> moves, {Offset? from}) async {
  final gesture = await tester.startGesture(from ?? tester.getCenter(frontCard));
  for (final dx in moves) {
    await gesture.moveBy(Offset(dx, 0));
    await tester.pump(const Duration(milliseconds: 16));
  }
  return gesture;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (way, dx) in [('left', -250.0), ('right', 250.0)]) {
    testWidgets('a swipe to the $way refuses the front card, which leaves that way', (tester) async {
      final app = await _open(tester);
      expect(frontTitle(tester), 'Flat 1');
      final rest = tester.getCenter(frontCard).dx;

      await tester.drag(frontCard, Offset(dx, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(app.hidden.state, ['l1']);
      expect(frontTitle(tester), 'Flat 2');
      expect((tester.getCenter(_card(1)).dx - rest) * dx.sign, greaterThan(dx.abs() * 0.8));
      await _frames(tester);
      expect(_card(1), findsNothing);
      expect(tester.getCenter(frontCard).dx, closeTo(rest, 0.5));
      expect(find.byType(SnackBar), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the card follows the finger, tilted and marked, and springs back short of the distance',
      (tester) async {
    final app = await _open(tester);
    final rest = tester.getRect(frontCard);
    final behind = tester.getRect(_card(2));
    expect(find.byKey(const ValueKey('deck-mark')), findsNothing);

    final gesture = await _hold(tester, [30, 50]);

    expect(tester.getCenter(frontCard).dx, greaterThan(rest.center.dx + 30));
    expect(find.descendant(of: frontCard, matching: find.byKey(const ValueKey('deck-mark'))), findsOneWidget);
    expect(find.descendant(of: frontCard, matching: find.text(_l.recNotInterested)), findsOneWidget);
    // The card behind has moved towards the front with it.
    expect((tester.getRect(_card(2)).center - rest.center).distance,
        lessThan((behind.center - rest.center).distance));

    await gesture.up();
    await _frames(tester);

    expect(app.hidden.state, isEmpty);
    expect(frontTitle(tester), 'Flat 1');
    expect(tester.getRect(frontCard), rest);
    expect(tester.getRect(_card(2)), behind);
    expect(find.byKey(const ValueKey('deck-mark')), findsNothing);
  });

  testWidgets('a short, fast fling refuses', (tester) async {
    final app = await _open(tester);

    await tester.fling(frontCard, const Offset(-60, 0), 1500);
    await _frames(tester);

    expect(app.hidden.state, ['l1']);
  });

  testWidgets('a fling back towards the middle keeps the card, however far it was', (tester) async {
    final app = await _open(tester);
    final gesture = await tester.startGesture(tester.getCenter(frontCard));
    var at = Duration.zero;
    for (final dx in [30.0, 100.0, 100.0, -25.0, -25.0, -25.0]) {
      at += const Duration(milliseconds: 10);
      await gesture.moveBy(Offset(dx, 0), timeStamp: at);
    }
    await gesture.up(timeStamp: at);
    await _frames(tester);

    expect(app.hidden.state, isEmpty);
    expect(frontTitle(tester), 'Flat 1');
  });

  testWidgets('several swipes in a row each refuse the next card', (tester) async {
    final app = await _open(tester);

    for (final dx in [-250.0, 250.0, -250.0, 250.0, -250.0]) {
      await tester.drag(frontCard, Offset(dx, 0));
      // The next swipe comes while the cards before it are still leaving.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
    }

    expect(app.hidden.state, ['l1', 'l2', 'l3', 'l4', 'l5']);
    expect(frontTitle(tester), 'Flat 6');
    await _frames(tester);
    expect(backCards, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('undo brings cards back from the side they left, and redo sends them there again', (tester) async {
    final app = await _open(tester);
    final rest = tester.getCenter(frontCard).dx;
    final all = deckTitles(tester);
    expect(_enabled(tester, undoButton), isFalse);
    expect(_enabled(tester, redoButton), isFalse);
    expect(find.text(_l.recPosition(1, 6)), findsOneWidget);
    for (final dx in [-250.0, 250.0, -250.0]) {
      await _swipe(tester, dx);
    }
    expect(deckTitles(tester), all.sublist(3));
    expect(find.text(_l.recPosition(4, 6)), findsOneWidget);

    for (final (i, side) in [(3, -1), (2, 1), (1, -1)]) {
      await tester.tap(undoButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(frontTitle(tester), 'Flat $i');
      expect((tester.getCenter(frontCard).dx - rest) * side, greaterThan(40), reason: 'Flat $i flies in');
      await _frames(tester);
      expect(tester.getCenter(frontCard).dx, closeTo(rest, 0.5));
    }
    expect(deckTitles(tester), all);
    expect(app.hidden.state, isEmpty);
    expect(_enabled(tester, undoButton), isFalse);
    expect(find.text(_l.recPosition(1, 6)), findsOneWidget);

    for (final (i, side) in [(1, -1), (2, 1), (3, -1)]) {
      await tester.tap(redoButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect((tester.getCenter(_card(i)).dx - rest) * side, greaterThan(20), reason: 'Flat $i leaves');
      await _frames(tester);
    }
    expect(app.hidden.state, ['l1', 'l2', 'l3']);
    expect(deckTitles(tester), all.sublist(3));
    expect(_enabled(tester, redoButton), isFalse);
    expect(_enabled(tester, undoButton), isTrue);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a new refusal clears what could be redone', (tester) async {
    await _open(tester);
    await _press(tester, refuseButton);
    await _press(tester, refuseButton);
    await _press(tester, undoButton);
    expect(_enabled(tester, redoButton), isTrue);

    await _swipe(tester, 250);

    expect(_enabled(tester, redoButton), isFalse);
    expect(_enabled(tester, undoButton), isTrue);
  });

  testWidgets('undo while the card is still leaving turns it round, with one card for the listing',
      (tester) async {
    await _open(tester);
    final rest = tester.getCenter(frontCard).dx;

    await tester.tap(refuseButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(undoButton);
    await tester.pump();

    expect(_card(1), findsOneWidget);
    expect(frontTitle(tester), 'Flat 1');
    await _frames(tester);
    expect(tester.getCenter(frontCard).dx, closeTo(rest, 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a card that takes the front while another is being dragged is not refused', (tester) async {
    final app = await _open(tester);
    final rest = tester.getCenter(frontCard).dx;
    final gesture = await _hold(tester, [30, 200]);

    // The list changes under the finger.
    app.hidden.hide('l1');
    await tester.pump();
    await gesture.moveBy(const Offset(80, 0));
    await gesture.up();
    await _frames(tester);

    expect(app.hidden.state, ['l1']);
    expect(frontTitle(tester), 'Flat 2');
    expect(tester.getCenter(frontCard).dx, closeTo(rest, 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the deck that is dragged up or down scrolls the page', (tester) async {
    final app = await _open(tester, size: const Size(420, 640));
    final top = tester.getTopLeft(frontCard).dy;

    // Mostly upwards, as a thumb scrolls.
    final from = tester.getTopLeft(frontCard) + const Offset(150, 150);
    await tester.timedDragFrom(from, const Offset(40, -220), const Duration(milliseconds: 300));
    await _frames(tester);

    expect(tester.getTopLeft(frontCard).dy, lessThan(top - 100));
    expect(app.hidden.state, isEmpty);
    expect(find.textContaining('page '), findsNothing);
  });

  testWidgets('a tap opens the listing', (tester) async {
    final app = await _open(tester);

    await tester.tap(frontCard);
    await _frames(tester);

    expect(find.text('page l1'), findsOneWidget);
    expect(app.hidden.state, isEmpty);
  });

  testWidgets('with a mouse, a click that slips opens the listing and a drag refuses', (tester) async {
    final app = await _open(tester);
    Future<void> mouse(List<double> moves) async {
      final gesture = await tester.startGesture(tester.getCenter(frontCard), kind: PointerDeviceKind.mouse);
      for (final dx in moves) {
        await gesture.moveBy(Offset(dx, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await _frames(tester);
    }

    await mouse([20, 100, 100]);
    expect(app.hidden.state, ['l1']);

    await mouse([3, 2]);
    expect(find.text('page l2'), findsOneWidget);
    expect(app.hidden.state, ['l1']);
  });

  testWidgets('a drag that starts on the heart neither moves the card nor refuses it', (tester) async {
    final app = await _open(tester, size: const Size(420, 640));
    final heart = find.descendant(of: frontCard, matching: find.byTooltip(_l.commonSave));
    final rest = tester.getRect(frontCard);

    final gesture = await _hold(tester, [-30, -200], from: tester.getCenter(heart));
    expect(tester.getRect(frontCard), rest);
    await gesture.up();
    await _frames(tester);
    expect(app.hidden.state, isEmpty);

    // The page still scrolls from there.
    await tester.timedDragFrom(tester.getCenter(heart), const Offset(0, -150), const Duration(milliseconds: 300));
    await _frames(tester);
    expect(tester.getTopLeft(frontCard).dy, lessThan(rest.top - 50));
    expect(app.hidden.state, isEmpty);
  });

  testWidgets('a phone taps back once as the drag passes the distance that refuses', (tester) async {
    final taps = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') taps.add(call.arguments);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await _open(tester);

    final gesture = await _hold(tester, [30, 40]);
    expect(taps, isEmpty);
    await gesture.moveBy(const Offset(120, 0));
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump();

    expect(taps, ['HapticFeedbackType.mediumImpact']);
    await gesture.up();
    await _frames(tester);
  });

  testWidgets('the keyboard opens the front card, refuses to a side, undoes and redoes', (tester) async {
    final app = await _open(tester);
    for (var i = 0; i < 40; i++) {
      if (FocusManager.instance.primaryFocus?.debugLabel == 'recommendation deck') break;
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'recommendation deck');
    Future<void> key(LogicalKeyboardKey key, {bool control = false, bool shift = false}) async {
      if (control) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(key);
      if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      if (control) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await _frames(tester);
    }

    await key(LogicalKeyboardKey.delete);
    await key(LogicalKeyboardKey.arrowRight);
    expect(app.hidden.state, ['l1', 'l2']);
    expect(app.hidden.lastMove!.side, 1);
    await key(LogicalKeyboardKey.keyZ, control: true);
    expect(app.hidden.state, ['l1']);
    await key(LogicalKeyboardKey.keyZ, control: true, shift: true);
    expect(app.hidden.state, ['l1', 'l2']);

    await key(LogicalKeyboardKey.enter);
    expect(find.text('page l3'), findsOneWidget);
  });

  testWidgets('a screen reader can refuse, undo and redo from the card, and hears the position', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = await _open(tester);
    Future<void> act(String label) async {
      final node = tester.getSemantics(frontCard);

      node.owner!.performAction(node.id, SemanticsAction.customAction,
          CustomSemanticsAction.getIdentifier(CustomSemanticsAction(label: label)));
      await _frames(tester);
    }

    await act(_l.recNotInterested);
    expect(app.hidden.state, ['l1']);
    expect(find.bySemanticsLabel(_l.recPositionLabel(2, 6)), findsOneWidget);
    await act(_l.commonUndo);
    expect(app.hidden.state, isEmpty);
    await act(_l.recRedo);
    expect(app.hidden.state, ['l1']);
    for (final button in [undoButton, refuseButton, redoButton]) {
      expect(tester.getSize(button).shortestSide, greaterThanOrEqualTo(48));
    }
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantics.dispose();
  });

  testWidgets('the end of the deck offers Undo and "Show them again"', (tester) async {
    final app = await _open(tester, count: 3);
    for (var i = 0; i < 3; i++) {
      await _press(tester, refuseButton);
    }

    expect(frontCard, findsNothing);
    expect(backCards, findsNothing);
    expect(refuseButton, findsNothing);
    expect(find.text(_l.recEndTitle), findsOneWidget);
    expect(find.text(_l.recHiddenCount(3)), findsOneWidget);

    await _press(tester, find.byKey(const ValueKey('deck-end-undo')));
    expect(frontTitle(tester), 'Flat 3');
    expect(_enabled(tester, redoButton), isTrue);

    await _press(tester, refuseButton);
    await _press(tester, find.text(_l.recShowAgain));
    expect(app.hidden.state, isEmpty);
    expect(deckTitles(tester), ['Flat 1', 'Flat 2', 'Flat 3']);
    // Nothing is left to undo: everything is back.
    expect(_enabled(tester, undoButton), isFalse);
    expect(_enabled(tester, redoButton), isFalse);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('with reduced motion the same happens without movement', (tester) async {
    final app = await _open(tester, reduceMotion: true);
    final rest = tester.getRect(frontCard);

    final gesture = await _hold(tester, [30, 200]);
    expect(tester.getRect(frontCard), rest);
    expect(find.byKey(const ValueKey('deck-mark')), findsOneWidget);
    await gesture.up();
    await tester.pump();

    expect(app.hidden.state, ['l1']);
    expect(_card(1), findsNothing);
    expect(frontTitle(tester), 'Flat 2');
    expect(tester.getRect(frontCard), rest);

    await tester.tap(undoButton);
    await tester.pump();
    await tester.pump();
    expect(frontTitle(tester), 'Flat 1');
    expect(tester.getRect(frontCard), rest);
    expect(find.byType(AnimatedSize), findsNothing);
  });

  for (final code in ['en', 'ar']) {
    testWidgets('the buttons and the counter lie on the photo, with nothing under the cards ($code)', (tester) async {
      await _open(tester, locale: Locale(code));
      final front = tester.getRect(frontCard);
      final photo = tester.widget<RecommendationCard>(frontCard).photoHeight;

      // The deck is as tall as its front card and the room of the cards behind.
      expect(tester.getRect(find.byType(RecommendationDeck)).bottom, closeTo(front.bottom, 0.5));
      final counter = find.byKey(const ValueKey('deck-counter'));
      for (final control in [undoButton, refuseButton, redoButton, counter]) {
        final box = tester.getRect(control);
        expect(box.left, greaterThanOrEqualTo(front.left));
        expect(box.right, lessThanOrEqualTo(front.right));
        expect(box.top, greaterThan(front.top));
        expect(box.bottom, lessThanOrEqualTo(front.top + photo));
      }
    });

    testWidgets('the cards behind peek out up and towards the end side ($code)', (tester) async {
      final app = await _open(tester, locale: Locale(code));
      final front = tester.getRect(frontCard);
      final second = tester.getRect(_card(2));
      final third = tester.getRect(_card(3));

      expect(second.top, closeTo(front.top - RecommendationDeck.peek, 0.5));
      expect(third.top, closeTo(front.top - 2 * RecommendationDeck.peek, 0.5));
      if (code == 'ar') {
        expect(second.left, closeTo(front.left - RecommendationDeck.peek, 0.5));
        expect(second.right, lessThan(front.right));
      } else {
        expect(second.right, closeTo(front.right + RecommendationDeck.peek, 0.5));
        expect(second.left, greaterThan(front.left));
      }

      // The button sends the card towards the start side.
      await _press(tester, refuseButton);
      expect(app.hidden.lastMove!.side, code == 'ar' ? 1 : -1);
      await _swipe(tester, 250);
      expect(app.hidden.lastMove!.side, 1);
      await _swipe(tester, -250);
      expect(app.hidden.lastMove!.side, -1);
      expect(app.hidden.state, ['l1', 'l2', 'l3']);
    });

    for (final dark in [false, true]) {
      final name = '$code, ${dark ? 'dark' : 'light'}';
      testWidgets('the deck, its buttons and its end fit 360 px at twice the text size ($name)', (tester) async {
        final l = lookupAppLocalizations(Locale(code));
        tester.view.physicalSize = const Size(360, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final listing = _listings(1).first;
        final pick = (rec: computeRecommendations(_me, [listing]).single, property: listing);
        var picks = [pick];
        late StateSetter change;
        await tester.pumpWidget(BlocProvider<SessionCubit>(
          create: (_) => SessionCubit(auth: FakeAuthRepository(), users: FakeUserRepository(profile: _me)),
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale(code),
            theme: dark ? AppTheme.dark : AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: StatefulBuilder(builder: (context, setState) {
                  change = setState;
                  return RecommendationsSection(
                    picks: picks,
                    passed: picks.isEmpty ? 12 : 0,
                    refused: 98,
                    onRefuse: (_, __) => true,
                    onUndo: () {},
                    onRedo: () {},
                    onShowHidden: () {},
                  );
                }),
              ),
            ),
          ),
        ));
        await _frames(tester);

        void inside(Finder what) {
          final rect = tester.getRect(what);
          expect(rect.left, greaterThanOrEqualTo(0), reason: '$what');
          expect(rect.right, lessThanOrEqualTo(360), reason: '$what');
        }

        expect(tester.takeException(), isNull);
        for (final what in [frontCard, undoButton, refuseButton, redoButton, find.text(l.recPosition(99, 99))]) {
          inside(what);
        }

        change(() => picks = []);
        await _frames(tester);
        expect(tester.takeException(), isNull);
        for (final text in [l.recEndTitle, l.recHiddenCount(12), l.commonUndo, l.recShowAgain]) {
          inside(find.text(text));
        }
      });
    }
  }

  testWidgets('only the front card counts as shown', (tester) async {
    final app = await _open(tester, learns: true);

    final saved = await app.local.read(_me.id, LocalStore.learning);

    expect((saved!['shown'] as Map).keys, ['l1']);
  });

  testWidgets('a refusal changes the weights, and undo and redo restore them exactly', (tester) async {
    final app = await _open(tester, count: 8, learns: true);
    final learning = app.learning!;
    for (var i = 4; i < 4 + LearnedWeights.minimumActions; i++) {
      await learning.record(LearnedAction.opened, 'l$i');
    }
    await _frames(tester);
    final seen = [learning.state.weights];
    final order = deckTitles(tester);

    for (final dx in [-250.0, 250.0, -250.0]) {
      await _swipe(tester, dx);
      expect(learning.state.weights.logs, isNot(seen.last.logs));
      seen.add(learning.state.weights);
    }
    expect(learning.state.weights.actions, seen.first.actions + 3);
    // The deck keeps its order: a refusal does not shuffle what is behind.
    expect(deckTitles(tester), order.sublist(3));

    for (var step = 2; step >= 0; step--) {
      await _press(tester, undoButton);
      expect(learning.state.weights.logs, seen[step].logs);
      expect(learning.state.weights.actions, seen[step].actions);
    }
    for (var step = 1; step <= 3; step++) {
      await _press(tester, redoButton);
      expect(learning.state.weights.logs, seen[step].logs);
      expect(learning.state.weights.actions, seen[step].actions);
    }
    // What is kept on the device is what is in force.
    final kept = LearnedWeights.fromMap((await app.local.read(_me.id, LocalStore.learning))!['weights']);
    expect(kept.logs, seen.last.logs);
  });

  testWidgets('another account starts with nothing to undo or redo', (tester) async {
    final app = await _open(tester);
    await _press(tester, refuseButton);
    await _press(tester, refuseButton);
    await _press(tester, undoButton);
    expect(app.hidden.undoable((_) => true), isNotNull);
    expect(app.hidden.redoable((_) => true), isNotNull);

    app.auth.emitUid(null);
    await _frames(tester);

    expect(app.hidden.undoable((_) => true), isNull);
    expect(app.hidden.redoable((_) => true), isNull);
    expect(app.hidden.broughtBack, isEmpty);
    expect(app.hidden.lastMove, isNull);

    app.auth.emitUid(_me.id);
    await _frames(tester);
    expect(_enabled(tester, undoButton), isFalse);
    expect(_enabled(tester, redoButton), isFalse);
  });

  testWidgets('a card Undo brought back leads the deck until the feed is refreshed', (tester) async {
    final app = await _open(tester);
    await _press(tester, refuseButton);
    await _press(tester, undoButton);
    expect(app.hidden.broughtBack, ['l1']);

    final refresh = tester.widget<RefreshIndicator>(find.byType(RefreshIndicator)).onRefresh();
    await _frames(tester);
    await refresh;
    await _frames(tester);

    expect(app.hidden.broughtBack, isEmpty);
    // The history is still there.
    expect(app.hidden.redoable((_) => true), isNotNull);
  });
}
