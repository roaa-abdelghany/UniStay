/// What a student's own actions say about how much each factor of the recommendations should count
/// for them. Worked out and kept on the device; see `recommendation_engine.dart` for the factors.
library;

import 'dart:math' as math;

/// The things a listing is scored on. Each has a starting weight in `recommendation_engine.dart`.
enum RecommendationFactor { price, campus, distance, type, amenities, rating, popularity, taste, search }

/// Something a student did with a listing, and how much it says about what they want.
enum LearnedAction {
  opened(1),
  saved(2),
  requested(3),

  /// Recommended on several days and never opened.
  skipped(-0.5),
  notInterested(-2);

  const LearnedAction(this.strength);

  /// Positive raises the factors the listing scores high on, negative lowers them.
  final double strength;

  /// Whether it counts towards [LearnedWeights.minimumActions]: a skip is something the student
  /// did not do.
  bool get counts => this != LearnedAction.skipped;
}

/// A multiple of its starting weight for each factor, between [minimum] and [maximum].
class LearnedWeights {
  const LearnedWeights({this.logs = const {}, this.actions = 0});

  /// Nothing learned: every factor keeps its starting weight.
  static const none = LearnedWeights();

  static const minimum = 0.5;
  static const maximum = 2.0;

  /// Before this many actions every weight stays where it started.
  static const minimumActions = 5;

  /// How far one action moves a weight: opening a listing that scores 0.5 above the others on a
  /// factor raises that weight by about 4%.
  static const rate = 0.08;

  /// How much of what was learned about a factor fades with each further action on it, so that
  /// chance choices do not add up to a taste, and an old taste gives way to a new one.
  static const fade = 0.03;

  /// The natural logarithm of each multiple, kept within the bounds. They gather from the first
  /// action but take effect only from [minimumActions] on.
  final Map<RecommendationFactor, double> logs;

  /// How many actions have been learned from.
  final int actions;

  bool get active => actions >= minimumActions;

  bool get isEmpty => actions == 0 && logs.isEmpty;

  /// The multiple of its starting weight that [factor] has now.
  double operator [](RecommendationFactor factor) =>
      active ? math.exp(logs[factor] ?? 0).clamp(minimum, maximum).toDouble() : 1;

  /// Learns from [action] on a listing that scored [advantage] (-1 to 1 for each factor) above the
  /// listings it stood among. Returns the new weights and the step taken, which [undo] takes back.
  ///
  /// A factor the listing scores high on moves with the action and one it scores low on moves the
  /// other way, so a factor that has nothing to do with the student's choices stays about level.
  (LearnedWeights, Map<RecommendationFactor, double>) learn(
    LearnedAction action,
    Map<RecommendationFactor, double> advantage,
  ) {
    final next = {...logs};
    final step = <RecommendationFactor, double>{};
    for (final MapEntry(:key, :value) in advantage.entries) {
      final before = next[key] ?? 0;
      final after = _bounded(before * (1 - fade) + rate * action.strength * value.clamp(-1, 1));
      if (after == before) continue;
      next[key] = after;
      step[key] = after - before;
    }
    return (LearnedWeights(logs: next, actions: actions + (action.counts ? 1 : 0)), step);
  }

  /// Takes back a [step] of [action].
  LearnedWeights undo(LearnedAction action, Map<RecommendationFactor, double> step) => LearnedWeights(
        logs: {
          ...logs,
          for (final MapEntry(:key, :value) in step.entries) key: _bounded((logs[key] ?? 0) - value),
        },
        actions: math.max(0, actions - (action.counts ? 1 : 0)),
      );

  static double _bounded(double log) => log.clamp(math.log(minimum), math.log(maximum)).toDouble();

  /// [factors] as JSON, and back. Unknown names and values that are not numbers are left out.
  static Map<String, double> factorsToMap(Map<RecommendationFactor, double> factors) =>
      {for (final MapEntry(:key, :value) in factors.entries) key.name: value};

  static Map<RecommendationFactor, double> factorsFrom(Object? saved) => {
        if (saved is Map)
          for (final factor in RecommendationFactor.values)
            if (saved[factor.name] case final num value when value.isFinite) factor: value.toDouble(),
      };

  Map<String, Object?> toMap() => {'logs': factorsToMap(logs), 'actions': actions};

  factory LearnedWeights.fromMap(Object? saved) {
    if (saved is! Map) return none;
    final actions = saved['actions'];
    return LearnedWeights(
      logs: factorsFrom(saved['logs']).map((k, v) => MapEntry(k, _bounded(v))),
      actions: actions is int && actions > 0 ? actions : 0,
    );
  }
}
