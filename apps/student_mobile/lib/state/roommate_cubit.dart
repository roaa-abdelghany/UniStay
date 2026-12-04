import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// Whether a notice of this code is about the home, so that it is read again.
bool isHomeNotice(String? code) => (code?.startsWith('fridge_') ?? false) || (code?.startsWith('chore_') ?? false);

/// How raising an alarm went.
enum RaiseResult { raised, tooSoon, failed }

class RoommateState {
  const RoommateState({this.home});

  /// Null while the student has moved in nowhere, or before that is known.
  final RoommateHome? home;
}

/// The signed-in student's roommate home. Read at sign in, when the app comes back to the front and
/// on request; a failed read keeps what was known. A notice about the fridge alarm reads it at once,
/// and while an alarm is on it is read again every [alarmEvery].
class RoommateCubit extends Cubit<RoommateState> {
  RoommateCubit({
    required SessionCubit session,
    HomeRepository? repository,
    Stream<List<AppNotification>>? notices,
  })  : _repository = repository,
        super(const RoommateState()) {
    _follow(session.state);
    _session = session.stream.listen(_follow);
    if (repository != null) {
      _lifecycle = AppLifecycleListener(onResume: refresh);
      _notices = notices?.listen(_notice);
    }
  }

  static const alarmEvery = Duration(seconds: 20);

  StreamSubscription<List<AppNotification>>? _notices;
  Timer? _watching;

  /// The alarm notices already acted on.
  final _noticed = <String>{};

  /// Alarms already announced on this device, so that each sounds once.
  final announced = <String>{};

  void _notice(List<AppNotification> notices) {
    var fresh = false;
    for (final n in notices) {
      if (isHomeNotice(n.code) && !n.read && _noticed.add(n.id)) fresh = true;
    }
    if (fresh) refresh();
  }

  @override
  void onChange(Change<RoommateState> change) {
    super.onChange(change);
    final on = change.nextState.home?.alarm?.open ?? false;
    if (!on) {
      _watching?.cancel();
      _watching = null;
    } else {
      _watching ??= Timer.periodic(alarmEvery, (_) {
        final shown = WidgetsBinding.instance.lifecycleState;
        if (shown == null || shown == AppLifecycleState.resumed) refresh();
      });
    }
  }

  Future<RaiseResult> raiseAlarm(String item) async {
    try {
      return await _stepAlarm((r) => r.raiseAlarm(item)) ? RaiseResult.raised : RaiseResult.failed;
    } on AppFailure {
      return RaiseResult.tooSoon;
    }
  }

  /// Each returns false when it could not be saved.
  Future<bool> voteOnAlarm(String caseId, String suspectId) =>
      _stepAlarm((r) => r.voteOnAlarm(caseId, suspectId));

  Future<bool> confessToAlarm(String caseId) => _stepAlarm((r) => r.confessToAlarm(caseId));

  Future<bool> callOffAlarm(String caseId) => _stepAlarm((r) => r.callOffAlarm(caseId));

  /// Each returns false when the board could not be changed; it is then read again.
  Future<bool> addChore(String name, {required int effort}) =>
      _changeChores((r) => r.addChore(name, effort: effort));

  Future<bool> stepChore(String id, ChoreStep step) => _changeChores((r) => r.stepChore(id, step));

  Future<bool> voteOnChore(String id, {required bool ok}) => _changeChores((r) => r.voteOnChore(id, ok: ok));

  Future<bool> _changeChores(Future<ChoreBoard> Function(HomeRepository repository) change) async {
    final repository = _repository;
    if (state.home == null || repository == null) return false;
    final student = _student;
    _turn++;
    try {
      final board = await change(repository);
      if (isClosed || student != _student) return true;
      _turn++;
      emit(RoommateState(home: state.home?.withChores(board)));
      return true;
    } catch (_) {
      if (!isClosed) unawaited(refresh());
      return false;
    }
  }

  /// Shows what the server answers; after a failure the home is read again. A refusal for being too
  /// soon is thrown on.
  Future<bool> _stepAlarm(Future<FridgeAlarm?> Function(HomeRepository repository) step) async {
    final repository = _repository;
    if (state.home == null || repository == null) return false;
    final student = _student;
    _turn++;
    try {
      final alarm = await step(repository);
      if (isClosed || student != _student) return true;
      _turn++;
      emit(RoommateState(home: state.home?.withAlarm(alarm)));
      return true;
    } on AppFailure {
      rethrow;
    } catch (_) {
      if (!isClosed) unawaited(refresh());
      return false;
    }
  }

  final HomeRepository? _repository;
  late final StreamSubscription<SessionState> _session;
  AppLifecycleListener? _lifecycle;
  String? _student;

  /// Counts the reads and changes, so that an older answer never replaces a newer one.
  int _turn = 0;
  int _statusTurn = 0;

  /// Fridge changes still on their way, and whether any of them ran beside another.
  int _writing = 0;
  bool _overlapped = false;

  void _follow(SessionState session) {
    final me = session.profile;
    final student = me != null && me.role == UserRole.student ? me.id : null;
    if (student == _student) return;
    _student = student;
    _turn++;
    _statusTurn++;
    _noticed.clear();
    announced.clear();
    emit(const RoommateState());
    refresh();
  }

  Future<void> refresh() async {
    final repository = _repository;
    if (repository == null || _student == null) return;
    final turn = ++_turn;
    try {
      final home = await repository.myHome();
      if (!isClosed && turn == _turn) emit(RoommateState(home: home));
    } catch (_) {}
  }

  /// Shows the new status at once. Returns false, with the old one back, when it could not be saved.
  Future<bool> setStatus(String status) async {
    final before = state.home;
    final repository = _repository;
    if (before == null || repository == null) return false;
    final old = before.members.where((m) => m.me).firstOrNull?.status;
    final turn = ++_statusTurn;
    _turn++;
    emit(RoommateState(home: before.withMyStatus(status)));
    try {
      await repository.setStatus(status);
      return true;
    } catch (_) {
      if (!isClosed && turn == _statusTurn && old != null) {
        emit(RoommateState(home: state.home?.withMyStatus(old)));
      }
      return false;
    }
  }

  /// Returns false when the item could not be put in.
  Future<bool> addToFridge(String name, {required bool shared}) =>
      _changeFridge((r) => r.addFridgeItem(name, shared: shared));

  Future<bool> shareFridgeItem(String id, {required bool shared}) => _changeFridge(
        (r) => r.shareFridgeItem(id, shared: shared),
        shown: (items) => [for (final i in items) i.id == id ? i.withShared(shared) : i],
      );

  Future<bool> removeFridgeItem(String id) => _changeFridge(
        (r) => r.removeFridgeItem(id),
        shown: (items) => [
          for (final i in items)
            if (i.id != id) i,
        ],
      );

  /// Shows [shown] at once and then what the server answers. After a failure, or when changes ran
  /// beside each other, the home is read again.
  Future<bool> _changeFridge(
    Future<List<FridgeItem>> Function(HomeRepository repository) change, {
    List<FridgeItem> Function(List<FridgeItem> items)? shown,
  }) async {
    final before = state.home;
    final repository = _repository;
    if (before == null || repository == null) return false;
    final student = _student;
    _turn++;
    if (_writing++ > 0) _overlapped = true;
    if (shown != null) emit(RoommateState(home: before.withFridge(shown(before.fridge))));
    List<FridgeItem>? after;
    try {
      after = await change(repository);
    } catch (_) {}
    _writing--;
    final saved = after != null;
    if (isClosed || student != _student || _writing > 0) return saved;
    final alone = !_overlapped;
    _overlapped = false;
    final home = state.home;
    if (home == null) return saved;
    _turn++;
    if (alone) emit(RoommateState(home: home.withFridge(after ?? before.fridge)));
    if (!alone || !saved) unawaited(refresh());
    return saved;
  }

  @override
  Future<void> close() {
    _lifecycle?.dispose();
    _lifecycle = null;
    _watching?.cancel();
    _notices?.cancel();
    _session.cancel();
    return super.close();
  }
}
