// The third tab: Saved until the student has moved in, then the roommate home.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_mobile/home_game/home_view.dart';
import 'package:student_mobile/home_game/pixel_food.dart';
import 'package:student_mobile/home_game/pixel_tasks.dart';
import 'package:student_mobile/screens/alarm_screens.dart';
import 'package:student_mobile/screens/fridge_sheet.dart';
import 'package:student_mobile/screens/roommate_home_screen.dart';
import 'package:student_mobile/screens/tasks_sheet.dart';
import 'package:student_mobile/state/roommate_cubit.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import 'fakes.dart';

const _milk = FridgeItem(id: 'milk', name: 'Milk', ownerId: 'student-2', shared: true);
const _cake = FridgeItem(id: 'cake', name: 'Cake', ownerId: 'student-2');
const _jam = FridgeItem(id: 'jam', name: 'Jam', ownerId: 'student-1', mine: true);

const _home = RoommateHome(propertyId: 'p1', title: 'Sunrise Residence', members: [
  Roommate(id: 'student-1', name: 'Sara', status: 'home', me: true),
  Roommate(id: 'student-2', name: 'Omar', status: 'cooking'),
], fridge: [_milk, _cake, _jam]);

class _Homes implements HomeRepository {
  _Homes(this.home);
  RoommateHome? home;
  bool failing = false;
  final saved = <String>[];

  @override
  Future<RoommateHome?> myHome() async => home;

  /// What the server answers to a step of the alarm.
  FridgeAlarm? next;
  bool tooSoon = false;

  Future<FridgeAlarm?> _step(String what) async {
    if (tooSoon) throw const AppFailure('soon', code: FailureCodes.rateLimited);
    if (failing) throw StateError('offline');
    saved.add(what);
    home = home!.withAlarm(next);
    return next;
  }

  @override
  Future<FridgeAlarm?> raiseAlarm(String item) => _step('raise $item');

  @override
  Future<FridgeAlarm?> voteOnAlarm(String caseId, String suspectId) => _step('vote $caseId $suspectId');

  @override
  Future<FridgeAlarm?> confessToAlarm(String caseId) => _step('confess $caseId');

  @override
  Future<FridgeAlarm?> callOffAlarm(String caseId) => _step('cancel $caseId');

  /// What the server answers to a change of the task board.
  ChoreBoard board = const ChoreBoard();

  Future<ChoreBoard> _chore(String what) async {
    if (failing) throw StateError('offline');
    saved.add(what);
    home = home!.withChores(board);
    return board;
  }

  @override
  Future<ChoreBoard> addChore(String name, {required int effort}) => _chore('add $name $effort');

  @override
  Future<ChoreBoard> stepChore(String id, ChoreStep step) => _chore('${step.name} $id');

  @override
  Future<ChoreBoard> voteOnChore(String id, {required bool ok}) => _chore('vote $id $ok');

  Future<List<FridgeItem>> _change(String what, List<FridgeItem> Function(List<FridgeItem>) change) async {
    if (failing) throw StateError('offline');
    saved.add(what);
    home = home!.withFridge(change(home!.fridge));
    return home!.fridge;
  }

  @override
  Future<List<FridgeItem>> addFridgeItem(String name, {required bool shared}) => _change(
      'add $name $shared',
      (items) => [FridgeItem(id: name, name: name, ownerId: 'student-1', shared: shared, mine: true), ...items]);

  @override
  Future<List<FridgeItem>> shareFridgeItem(String id, {required bool shared}) =>
      _change('share $id $shared', (items) => [for (final i in items) i.id == id ? i.withShared(shared) : i]);

  @override
  Future<List<FridgeItem>> removeFridgeItem(String id) => _change('remove $id', (items) => [
        for (final i in items)
          if (i.id != id) i,
      ]);

  @override
  Future<void> setStatus(String status) async {
    if (failing) throw StateError('offline');
    saved.add(status);
  }
}

Future<RoommateCubit> _cubit(WidgetTester tester, HomeRepository homes,
    {Stream<List<AppNotification>>? notices}) async {
  final services = buildServices(users: FakeUserRepository(profile: studentProfile));
  final auth = services.auth as FakeAuthRepository;
  final session = SessionCubit(auth: auth, users: services.users);
  final cubit = RoommateCubit(session: session, repository: homes, notices: notices);
  addTearDown(() async {
    unawaited(cubit.close());
    await session.close();
  });
  auth.emitUid(studentProfile.id);
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  return cubit;
}

Widget _screen(RoommateCubit cubit, {Locale locale = const Locale('en'), bool gate = false}) {
  final screen = BlocBuilder<RoommateCubit, RoommateState>(
    builder: (_, state) => state.home == null ? const SizedBox() : RoommateHomeScreen(home: state.home!),
  );
  return BlocProvider.value(
    value: cubit,
    child: MaterialApp(
      theme: AppTheme.light,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: gate ? AlarmGate(child: screen) : screen,
    ),
  );
}

FridgeAlarm _alarm({
  bool mine = false,
  AlarmOutcome outcome = AlarmOutcome.open,
  String culpritId = '',
  bool iAnswered = false,
}) =>
    FridgeAlarm(
      id: 'c1',
      item: 'Milk',
      reporterId: mine ? 'student-1' : 'student-2',
      players: const ['student-1', 'student-2', 'student-3'],
      mine: mine,
      outcome: outcome,
      culpritId: culpritId,
      count: culpritId.isEmpty ? 0 : 2,
      voted: 2,
      answered: iAnswered ? const ['student-1'] : const [],
      iAnswered: iAnswered,
    );

RoommateHome _three({FridgeAlarm? alarm}) => RoommateHome(
      propertyId: 'p1',
      title: 'Sunrise Residence',
      members: [..._home.members, const Roommate(id: 'student-3', name: 'Mona', status: 'studying')],
      fridge: _home.fridge,
      alarm: alarm,
    );

void main() {
  testWidgets('someone who has moved in sees the home and their roommates', (tester) async {
    final cubit = await _cubit(tester, _Homes(_home));
    await tester.pumpWidget(_screen(cubit));
    await tester.pump();

    expect(find.byType(HomeView), findsOneWidget);
    expect(find.text('Sunrise Residence'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Omar'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Omar'), findsOneWidget);
  });

  testWidgets('a chosen status is shown and saved, and put back when saving fails', (tester) async {
    final homes = _Homes(_home);
    final cubit = await _cubit(tester, homes);
    String mine() => cubit.state.home!.members.first.status;

    expect(await cubit.setStatus('studying'), isTrue);
    expect(homes.saved, ['studying']);
    expect(mine(), 'studying');

    homes.failing = true;
    expect(await cubit.setStatus('away'), isFalse);
    expect(mine(), 'studying');
  });

  Future<void> choose(WidgetTester tester, String id) async {
    await tester.ensureVisible(find.byKey(Key('fridge-item-$id')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('fridge-item-$id')));
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, _Homes homes, {Locale locale = const Locale('en')}) async {
    final cubit = await _cubit(tester, homes);
    await tester.pumpWidget(_screen(cubit, locale: locale));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('open-fridge')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-fridge')));
    await tester.pumpAndSettle();
  }

  testWidgets('the fridge shows who owns what, and offers only what may be done', (tester) async {
    await open(tester, _Homes(_home));
    expect(find.byType(FridgeSheet), findsOneWidget);
    expect(find.byKey(const Key('fridge-details')), findsNothing);

    await choose(tester, 'jam');
    expect(find.byKey(const Key('fridge-remove-jam')), findsOneWidget);
    expect(find.byKey(const Key('fridge-share-jam')), findsOneWidget);

    await choose(tester, 'milk');
    expect(find.text('From Omar'), findsOneWidget);
    expect(find.byKey(const Key('fridge-used-milk')), findsOneWidget);
    expect(find.byKey(const Key('fridge-remove-milk')), findsNothing);

    await choose(tester, 'cake');
    expect(find.text("Omar's own, ask first"), findsOneWidget);
    expect(find.byKey(const Key('fridge-used-cake')), findsNothing);
    expect(find.byKey(const Key('fridge-remove-cake')), findsNothing);
  });

  testWidgets('an item is put in, shared and taken out', (tester) async {
    final homes = _Homes(_home);
    await open(tester, homes);
    await tester.enterText(find.byKey(const Key('fridge-input')), '  Eggs ');
    await tester.tap(find.byKey(const Key('fridge-shared')));
    await tester.tap(find.byKey(const Key('fridge-add')));
    await tester.pumpAndSettle();
    expect(find.text('Eggs'), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('fridge-input'))).controller!.text, isEmpty);

    await choose(tester, 'jam');
    await tester.ensureVisible(find.byKey(const Key('fridge-share-jam')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fridge-share-jam')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('fridge-remove-jam')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fridge-remove-jam')));
    await tester.pumpAndSettle();
    expect(find.text('Jam'), findsNothing);
    expect(homes.saved, ['add Eggs true', 'share jam true', 'remove jam']);
  });

  testWidgets("a roommate's shared item is used up only after a yes", (tester) async {
    final homes = _Homes(_home);
    await open(tester, homes);
    await choose(tester, 'milk');
    await tester.ensureVisible(find.byKey(const Key('fridge-used-milk')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fridge-used-milk')));
    await tester.pumpAndSettle();
    expect(homes.saved, isEmpty);
    await tester.tap(find.text('Used up').last);
    await tester.pumpAndSettle();
    expect(homes.saved, ['remove milk']);
    expect(find.text('Milk'), findsNothing);
  });

  testWidgets('a change that fails is put back', (tester) async {
    final homes = _Homes(_home);
    final cubit = await _cubit(tester, homes);
    homes.failing = true;
    expect(await cubit.removeFridgeItem('jam'), isFalse);
    expect(cubit.state.home!.fridge.map((i) => i.id), ['milk', 'cake', 'jam']);
    expect(await cubit.addToFridge('Eggs', shared: false), isFalse);
    expect(cubit.state.home!.fridge, hasLength(3));
  });

  testWidgets('a failed status is put back though the fridge changed meanwhile', (tester) async {
    final homes = _Homes(_home);
    final cubit = await _cubit(tester, homes);
    homes.failing = true;
    final status = cubit.setStatus('away');
    homes.failing = false;
    await cubit.removeFridgeItem('jam');
    expect(await status, isFalse);
    expect(cubit.state.home!.members.first.status, 'home');
    expect(cubit.state.home!.fridge, hasLength(2));
  });

  testWidgets('the fridge fits a narrow phone with large Arabic text', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, _Homes(_home), locale: const Locale('ar'));
    expect(find.byType(FridgeSheet), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  Future<void> tap(WidgetTester tester, Key key) async {
    await tester.ensureVisible(find.byKey(key));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(key));
    await tester.pumpAndSettle();
  }

  testWidgets('the alarm is raised for what went missing, and sounds', (tester) async {
    final homes = _Homes(_three())..next = _alarm(mine: true);
    final cubit = await _cubit(tester, homes);
    await tester.pumpWidget(_screen(cubit, gate: true));
    await tester.pump();
    await tap(tester, const Key('raise-alarm'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Jam'));
    await tester.pumpAndSettle();
    await tap(tester, const Key('alarm-send'));
    expect(homes.saved, ['raise Jam']);
    expect(find.byKey(const Key('alarm-screen')), findsOneWidget);
    expect(find.text('You say someone took your Milk'), findsWidgets);
    await tap(tester, const Key('alarm-later'));
    expect(find.byKey(const Key('alarm-screen')), findsNothing);
    expect(find.byKey(const Key('alarm-card')), findsOneWidget);
    expect(find.byKey(const Key('raise-alarm')), findsNothing);
    // Closing the screen stops the watching of an open case.
    unawaited(cubit.close());
  });

  testWidgets('a roommate hears it once, picks a suspect and waits', (tester) async {
    final homes = _Homes(_three(alarm: _alarm()))..next = _alarm(iAnswered: true);
    final cubit = await _cubit(tester, homes);
    await tester.pumpWidget(_screen(cubit, gate: true));
    await tester.pumpAndSettle();
    expect(find.text('Omar says someone took the Milk'), findsWidgets);
    await tap(tester, const Key('alarm-find'));
    expect(find.byType(CaseSheet), findsOneWidget);
    // Neither the reporter nor myself can be named.
    expect(find.byKey(const Key('suspect-student-2')), findsNothing);
    expect(find.byKey(const Key('suspect-student-1')), findsNothing);
    await tap(tester, const Key('suspect-student-3'));
    await tap(tester, const Key('alarm-vote'));
    expect(homes.saved, ['vote c1 student-3']);
    expect(find.text('Waiting for the others'), findsWidgets);
    expect(find.byKey(const Key('alarm-vote')), findsNothing);
    expect(find.byKey(const Key('alarm-screen')), findsNothing);
    unawaited(cubit.close());
  });

  testWidgets('owning up is asked about first and shows the imposter', (tester) async {
    final homes = _Homes(_three(alarm: _alarm()))
      ..next = _alarm(outcome: AlarmOutcome.confessed, culpritId: 'student-1');
    final cubit = await _cubit(tester, homes);
    await tester.pumpWidget(_screen(cubit, gate: true));
    await tester.pumpAndSettle();
    await tap(tester, const Key('alarm-find'));
    await tap(tester, const Key('alarm-confess'));
    expect(homes.saved, isEmpty);
    await tester.tap(find.text('It was me').last);
    await tester.pumpAndSettle();
    expect(homes.saved, ['confess c1']);
    expect(find.byKey(const Key('alarm-result')), findsOneWidget);
    expect(find.text('IMPOSTER'), findsOneWidget);
    expect(find.text('You owned up'), findsWidgets);
    unawaited(cubit.close());
  });

  testWidgets('a suspect is shown with the votes, as a guess', (tester) async {
    final cubit = await _cubit(
        tester, _Homes(_three(alarm: _alarm(outcome: AlarmOutcome.suspect, culpritId: 'student-3'))));
    await tester.pumpWidget(_screen(cubit, gate: true));
    await tester.pumpAndSettle();
    // A closed case sounds no alarm.
    expect(find.byKey(const Key('alarm-screen')), findsNothing);
    await tap(tester, const Key('alarm-card'));
    expect(find.text('The house suspects Mona'), findsWidgets);
    expect(find.text('2 of 2 votes'), findsOneWidget);
    expect(find.text('A vote is a guess, not proof.'), findsOneWidget);
    unawaited(cubit.close());
  });

  testWidgets('an alarm too soon after the last says so', (tester) async {
    final homes = _Homes(_three())..tooSoon = true;
    final cubit = await _cubit(tester, homes);
    expect(await cubit.raiseAlarm('Milk'), RaiseResult.tooSoon);
    expect(cubit.state.home!.alarm, isNull);
    unawaited(cubit.close());
  });

  testWidgets('a notice of the alarm reads the home at once, and an open case again later', (tester) async {
    final notices = StreamController<List<AppNotification>>();
    addTearDown(notices.close);
    final homes = _Homes(_three());
    final cubit = await _cubit(tester, homes, notices: notices.stream);
    expect(cubit.state.home!.alarm, isNull);
    homes.home = _three(alarm: _alarm());
    notices.add([
      const AppNotification(
          id: 'fridge_alarm-c1', title: 't', body: 'b', type: NotificationType.match, read: false, createdAt: 1, code: 'fridge_alarm'),
    ]);
    await tester.pump();
    await tester.pump();
    expect(cubit.state.home!.alarm?.open, isTrue);
    homes.home = _three(alarm: _alarm(outcome: AlarmOutcome.unsolved));
    await tester.pump(RoommateCubit.alarmEvery);
    await tester.pump();
    expect(cubit.state.home!.alarm?.open, isFalse);
    unawaited(cubit.close());
  });

  testWidgets('the alarm and the game fit a narrow phone with large Arabic text', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final cubit = await _cubit(tester, _Homes(_three(alarm: _alarm())));
    await tester.pumpWidget(_screen(cubit, locale: const Locale('ar'), gate: true));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tap(tester, const Key('alarm-find'));
    expect(find.byType(CaseSheet), findsOneWidget);
    expect(tester.takeException(), isNull);
    unawaited(cubit.close());
  });

  test('every drawing is 16 pixels wide in known colours, and names find their drawing', () {
    for (final rows in [...foodArt.values, sirenArt, lockArt, crownArt, pinArt, ...taskArt.values]) {
      expect(rows, hasLength(16));
      for (final row in rows) {
        expect(row.length, 16, reason: row);
        expect(row.split('').every((c) => c == '.' || pixelColors.containsKey(c)), isTrue, reason: row);
      }
    }
    expect(foodArt.keys, containsAll(Food.values));
    expect([for (final name in ['Milk', 'حليب', 'Mango juice', 'Eggs', 'Eggplant', 'Watermelon', 'Cheese', 'Leftovers']) foodFor(name)], [
      Food.milk, Food.milk, Food.juice, Food.eggs, Food.vegetable, Food.fruit, Food.cheese, Food.jar,
    ]);
  });

  const board = ChoreBoard(
    tasks: [
      Chore(id: 'open', name: 'Dishes', effort: 2, points: 10, byMe: true),
      Chore(id: 'mine', name: 'Trash', status: ChoreStatus.taken, whoId: 'student-1', mine: true),
      Chore(id: 'check', name: 'Floor', status: ChoreStatus.checking, whoId: 'student-2', need: 2, yes: 1),
    ],
    scores: [(id: 'student-2', points: 15), (id: 'student-1', points: 0)],
    done: [(name: 'Water', whoId: 'student-2', points: 15)],
  );

  Future<_Homes> openBoard(WidgetTester tester, {Locale locale = const Locale('en'), ChoreBoard chores = board}) async {
    final homes = _Homes(_home.withChores(chores))..board = chores;
    final cubit = await _cubit(tester, homes);
    await tester.pumpWidget(_screen(cubit, locale: locale));
    await tester.pump();
    await tap(tester, const Key('open-tasks'));
    expect(find.byType(TasksSheet), findsOneWidget);
    return homes;
  }

  testWidgets('the board offers on each task only what may be done', (tester) async {
    await openBoard(tester);
    expect(find.byKey(const Key('task-take-open')), findsOneWidget);
    expect(find.byKey(const Key('task-remove-open')), findsOneWidget);
    expect(find.byKey(const Key('task-done-mine')), findsOneWidget);
    expect(find.byKey(const Key('task-drop-mine')), findsOneWidget);
    expect(find.byKey(const Key('task-take-mine')), findsNothing);
    expect(find.byKey(const Key('task-yes-check')), findsOneWidget);
    expect(find.byKey(const Key('task-no-check')), findsOneWidget);
    expect(find.text('Did Omar do it?'), findsOneWidget);
    expect(find.text('Water: Omar, 15 pts'), findsOneWidget);
  });

  testWidgets('tasks are taken, finished, checked and given up', (tester) async {
    final homes = await openBoard(tester);
    for (final key in ['task-take-open', 'task-done-mine', 'task-drop-mine', 'task-yes-check', 'task-no-check']) {
      await tap(tester, Key(key));
    }
    expect(homes.saved, ['take open', 'done mine', 'drop mine', 'vote check true', 'vote check false']);
  });

  testWidgets('a task is pinned from a suggestion with how hard it is', (tester) async {
    final homes = await openBoard(tester, chores: const ChoreBoard());
    expect(find.text('Nothing on the board. Pin the first task.'), findsOneWidget);
    await tap(tester, const Key('task-new'));
    await tester.tap(find.widgetWithText(ActionChip, 'Take out the trash'));
    await tester.pumpAndSettle();
    await tap(tester, const Key('task-effort-3'));
    await tap(tester, const Key('task-pin'));
    expect(homes.saved, ['add Take out the trash 3']);
    expect(find.byKey(const Key('task-name')), findsNothing);
  });

  testWidgets('the board fits a narrow phone with large Arabic text', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openBoard(tester, locale: const Locale('ar'));
    await tap(tester, const Key('task-new'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a home that is gone is no longer shown after a refresh', (tester) async {
    final homes = _Homes(_home);
    final cubit = await _cubit(tester, homes);
    expect(cubit.state.home, isNotNull);
    homes.home = null;
    await cubit.refresh();
    expect(cubit.state.home, isNull);
  });

  testWidgets('the screen fits a narrow phone with large Arabic text', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final cubit = await _cubit(tester, _Homes(_home));
    await tester.pumpWidget(_screen(cubit, locale: const Locale('ar')));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
