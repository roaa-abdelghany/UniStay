import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

import 'student_state.dart';

class LearningState {
  const LearningState({this.enabled = true, this.weights = LearnedWeights.none, this.version = 0});

  /// The student's switch.
  final bool enabled;
  final LearnedWeights weights;

  /// Goes up when the recommendations should change at once: what was saved has been read, the
  /// student turned the switch or reset what was learned, or the account changed. Learning from an
  /// action does not raise it, so that a card does not move from under the finger.
  final int version;

  /// What the recommendations are ranked with; null while learning is off.
  LearnedWeights? get ranking => enabled ? weights : null;
}

/// One action learned from in this run of the app, which can be taken out again.
class _Step {
  _Step(this.action, this.advantage);

  final LearnedAction action;

  /// How far the listing stood above the others on each factor when it was acted on.
  final Map<RecommendationFactor, double> advantage;

  /// False once Undo has taken it back.
  bool applies = true;
}

/// What one "Not interested" taught, which Undo takes back and Redo puts again. It is filled in once
/// the listing has been learned from, and stays empty when the refusal taught nothing (learning off,
/// or the listing was refused before).
class Lesson {
  Lesson._(this.listingId, this._generation);

  final String listingId;
  final int _generation;
  _Step? _step;
}

/// Learns from what the student does with listings how much each factor of the recommendations
/// counts for them. Kept on this device for each account; signing out forgets it with everything
/// else. Nothing of it is sent anywhere.
class LearningCubit extends Cubit<LearningState> {
  LearningCubit({
    SessionCubit? session,
    LocalStore? local,
    PropertyRepository? properties,
    HomeFeedCubit? feed,
    DateTime Function()? clock,
  })  : _session = session,
        _local = local,
        _properties = properties,
        _feed = feed,
        _clock = clock ?? DateTime.now,
        super(const LearningState()) {
    if (session != null) {
      _sessionSub = session.stream.listen((s) => _follow(s.profile?.id));
      _follow(session.state.profile?.id);
    }
  }

  /// A listing recommended on this many days without being acted on counts as skipped once.
  static const daysBeforeSkip = 3;

  /// How many listings are remembered of each kind; the oldest are forgotten first.
  static const _actedLimit = 300;
  static const _shownLimit = 100;

  final SessionCubit? _session;
  final LocalStore? _local;
  final PropertyRepository? _properties;
  final HomeFeedCubit? _feed;
  final DateTime Function() _clock;
  StreamSubscription<SessionState>? _sessionSub;
  String? _uid;

  /// `action:listing` already learned from, so that repeating an action teaches nothing more.
  var _acted = <String>{};

  /// For each recommended listing not acted on: on how many days it was shown, and the last one.
  var _shown = <String, (int, String)>{};

  /// The weights as they were read, and what has been learned since, in order. The weights in force
  /// are the first with every step that applies, so that taking one back leaves exactly what there
  /// would have been without it, whatever came after. At most one step for each action on a listing
  /// (and one for each skip), so the list stays short.
  var _base = LearnedWeights.none;
  final _steps = <_Step>[];

  /// The last change asked for. Each waits for the one before, the first for what was saved.
  Future<void> _last = Future.value();

  /// Goes up when the account changes or learning is reset: what was asked before no longer counts.
  int _generation = 0;

  Future<void> _then(Future<void> Function() body) => _last = _last.then((_) async {
        if (isClosed) return;
        try {
          await body();
        } catch (_) {
          // Learning is a convenience: nothing else depends on it.
        }
      });

  void _emit({bool? enabled, LearnedWeights? weights, bool atOnce = false}) {
    if (isClosed) return;
    emit(LearningState(
      enabled: enabled ?? state.enabled,
      weights: weights ?? state.weights,
      version: state.version + (atOnce ? 1 : 0),
    ));
  }

  void _clear() {
    _acted = {};
    _shown = {};
    _base = LearnedWeights.none;
    _steps.clear();
  }

  LearnedWeights _replay() => _steps
      .where((step) => step.applies)
      .fold(_base, (weights, step) => weights.learn(step.action, step.advantage).$1);

  void _follow(String? uid) {
    if (uid == _uid) return;
    _uid = uid;
    _generation++;
    _clear();
    _emit(enabled: true, weights: LearnedWeights.none, atOnce: true);
    final local = _local;
    if (uid == null || local == null) return;
    final generation = _generation;
    _then(() async {
      final saved = await local.read(uid, LocalStore.learning);
      if (saved == null || generation != _generation) return;
      final acted = saved['acted'];
      final shown = saved['shown'];
      _acted = {if (acted is List) ...acted.whereType<String>()};
      _shown = {
        if (shown is Map)
          for (final MapEntry(:key, :value) in shown.entries)
            if (value case [final int days, final String last]) '$key': (days, last),
      };
      _base = LearnedWeights.fromMap(saved['weights']);
      _emit(
        enabled: saved['enabled'] != false,
        weights: _base,
        atOnce: true,
      );
    });
  }

  static void _trim<T>(Map<String, T> map, int limit) {
    while (map.length > limit) {
      map.remove(map.keys.first);
    }
  }

  Future<void> _save() async {
    final uid = _uid;
    if (uid == null) return;
    while (_acted.length > _actedLimit) {
      _acted.remove(_acted.first);
    }
    _trim(_shown, _shownLimit);
    await _local?.write(uid, LocalStore.learning, {
      'enabled': state.enabled,
      'weights': state.weights.toMap(),
      'acted': _acted.toList(),
      'shown': {
        for (final MapEntry(:key, value: (days, last)) in _shown.entries) key: [days, last],
      },
    });
  }

  static String _key(LearnedAction action, String id) => '${action.name}:$id';

  /// Learns from [action] on the listing [id]; null when there was nothing to learn from. [listing]
  /// saves reading it when the caller has it.
  Future<_Step?> _learn(LearnedAction action, String id, Property? listing, int generation) async {
    final feed = _feed?.state;
    var target = listing ?? [...?feed?.pool, ...?feed?.history].where((p) => p.id == id).firstOrNull;
    // Bounded, so that a read that never answers does not hold up what was asked after it.
    target ??= (await _properties?.byIds([id]).timeout(const Duration(seconds: 10)))
        ?.where((p) => p.id == id)
        .firstOrNull;
    if (target == null || generation != _generation) return null;
    var me = _session?.state.profile;
    // With a university chosen on the home screen, its listings are judged from that campus, as
    // they are ranked.
    if (feed != null && feed.university == target.university) me = me?.copyWith(university: feed.university);
    final advantage = factorAdvantage(
      me,
      target,
      feed?.pool ?? const [],
      history: feed?.history ?? const [],
    );
    // Nothing to compare it with, so nothing is learned.
    if (advantage.isEmpty) return null;
    final step = _Step(action, advantage);
    _steps.add(step);
    _emit(weights: state.weights.learn(action, advantage).$1);
    return step;
  }

  Future<_Step?> _record(LearnedAction action, String id, Property? listing, int generation) async {
    final key = _key(action, id);
    if (generation != _generation || _uid == null || !state.enabled || _acted.contains(key)) return null;
    // The account may have changed while the listing was read.
    final step = await _learn(action, id, listing, generation);
    if (step == null || generation != _generation) return null;
    _acted.add(key);
    _shown.remove(id);
    await _save();
    return step;
  }

  /// Learns from something the student did with the listing [id]. Each kind of action on a listing
  /// counts once.
  Future<void> record(LearnedAction action, String id, {Property? listing}) {
    final generation = _generation;
    return _then(() => _record(action, id, listing, generation));
  }

  /// Learns from "Not interested" on the listing [id], and hands back what it taught so that it can
  /// be taken back.
  Lesson dismiss(String id, {Property? listing}) {
    final lesson = Lesson._(id, _generation);
    unawaited(_then(() async {
      lesson._step = await _record(LearnedAction.notInterested, id, listing, lesson._generation);
    }));
    return lesson;
  }

  /// Takes back what [lesson] taught: the weights are then those there would be without it.
  Future<void> takeBack(Lesson lesson) => _apply(lesson, false);

  /// Puts back what [takeBack] took.
  Future<void> reapply(Lesson lesson) => _apply(lesson, true);

  Future<void> _apply(Lesson lesson, bool applies) => _then(() async {
        final step = lesson._step;
        if (lesson._generation != _generation || step == null || step.applies == applies) return;
        final key = _key(step.action, lesson.listingId);
        if (applies) {
          // Nothing more is learned while the switch is off.
          if (!state.enabled || !_acted.add(key)) return;
          _shown.remove(lesson.listingId);
        } else {
          _acted.remove(key);
        }
        step.applies = applies;
        _emit(weights: _replay());
        await _save();
      });

  /// [listings] are being recommended. One shown on [daysBeforeSkip] days and never acted on is
  /// learned from as skipped, and its days start again.
  Future<void> shown(List<Property> listings) {
    final generation = _generation;
    return _then(() async {
      if (generation != _generation || _uid == null || !state.enabled) return;
      final now = _clock();
      final today = '${now.year}-${now.month}-${now.day}';
      var changed = false;
      final me = _session?.state.profile;
      // Opened or saved before, perhaps on another device: showing it again is not passing it over.
      final known = {...?me?.favorites, ...?me?.recentlyViewed};
      for (final p in listings) {
        if (known.contains(p.id) || LearnedAction.values.any((a) => a.counts && _acted.contains(_key(a, p.id)))) {
          continue;
        }
        final (days, last) = _shown[p.id] ?? (0, '');
        if (last == today) continue;
        var count = days + 1;
        if (count >= daysBeforeSkip) {
          await _learn(LearnedAction.skipped, p.id, p, generation);
          if (generation != _generation) return;
          count = 0;
        }
        // Moved to the end, so that the listings seen longest ago are forgotten first.
        _shown
          ..remove(p.id)
          ..[p.id] = (count, today);
        changed = true;
      }
      if (changed) await _save();
    });
  }

  /// The student's switch. What was learned is kept while it is off, and nothing more is learned.
  Future<void> setEnabled(bool enabled) {
    _emit(enabled: enabled, atOnce: true);
    final generation = _generation;
    return _then(() async {
      if (generation != _generation) return;
      // What was saved may have been read since the switch was turned.
      _emit(enabled: enabled, atOnce: state.enabled != enabled);
      await _save();
    });
  }

  /// Forgets everything learned. The switch stays as it is.
  Future<void> reset() {
    // After what was saved has been read, so that the switch is not lost.
    return _then(() async {
      _generation++;
      _clear();
      _emit(weights: LearnedWeights.none, atOnce: true);
      await _save();
    });
  }

  @override
  Future<void> close() {
    _sessionSub?.cancel();
    return super.close();
  }
}
