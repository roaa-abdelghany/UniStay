// What recommendations learn from a student's actions, tried with simulated students, and the rules
// that hold whatever was learned.
import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

const _uni = 'Cairo University, Giza';
final _now = DateTime(2026, 11, 30);

Property _p(
  String id, {
  int rent = 3000,
  double km = 1,
  double rating = 4,
  int views = 0,
  int saves = 0,
  int requests = 0,
  List<String> amenities = const ['Wi-Fi'],
  DateTime? created,
  bool hidden = false,
  String uni = _uni,
}) =>
    Property(
      id: id,
      title: 'Prop $id',
      address: 'Street $id',
      area: 'Area $id',
      university: uni,
      distanceKm: km,
      monthlyRent: rent,
      deposit: rent,
      additionalCosts: '',
      type: PropertyType.apartment,
      gender: GenderPref.any,
      furnished: true,
      rooms: 2,
      availableBeds: 1,
      availability: AvailabilityStatus.available,
      featured: false,
      rating: rating,
      reviewCount: 20,
      views: views,
      favoritesCount: saves,
      requestsCount: requests,
      description: '',
      rules: const [],
      amenities: amenities,
      photos: const [],
      landlordId: 'l-$id',
      landlordName: 'L',
      landlordPhone: '',
      nearbyServices: const [],
      createdAt: created?.millisecondsSinceEpoch ?? 0,
      hidden: hidden,
    );

const _student = UserProfile(
  id: 'u',
  name: 'S',
  email: 's@cu.edu.eg',
  role: UserRole.student,
  university: _uni,
  budget: 5000,
);

/// Listings whose rent, distance and rating vary independently of each other.
List<Property> _market(math.Random random) => [
      for (var i = 0; i < 60; i++)
        _p(
          '$i',
          rent: 2000 + random.nextInt(6000),
          km: random.nextInt(60) / 10,
          rating: 2 + random.nextInt(31) / 10,
        ),
    ];

/// A student who, shown a few listings at a time, opens, saves and requests the one [taste] likes
/// best and is not interested in the one it likes least.
LearnedWeights _simulate(num Function(Property) taste, {int rounds = 60, int seed = 1}) {
  final random = math.Random(seed);
  final market = _market(random);
  var weights = LearnedWeights.none;
  for (var round = 0; round < rounds; round++) {
    final shown = ([...market]..shuffle(random)).take(5).toList()..sort((a, b) => taste(b).compareTo(taste(a)));
    for (final (action, p) in [
      (LearnedAction.opened, shown.first),
      if (round % 3 == 0) (LearnedAction.saved, shown.first),
      if (round % 7 == 0) (LearnedAction.requested, shown.first),
      if (round % 2 == 0) (LearnedAction.skipped, shown.last),
      if (round % 5 == 0) (LearnedAction.notInterested, shown.last),
    ]) {
      weights = weights.learn(action, factorAdvantage(_student, p, market)).$1;
      for (final factor in RecommendationFactor.values) {
        expect(weights[factor], inInclusiveRange(LearnedWeights.minimum, LearnedWeights.maximum), reason: factor.name);
      }
    }
  }
  return weights;
}

void main() {
  const near = {RecommendationFactor.distance: 0.5, RecommendationFactor.rating: -0.5};

  group('simulated students', () {
    for (final seed in [1, 2, 3]) {
      test('one who wants to be near campus weighs distance more (seed $seed)', () {
        final learned = _simulate((p) => -p.distanceKm, seed: seed);
        expect(learned[RecommendationFactor.distance], greaterThan(1.5));
        for (final other in [RecommendationFactor.price, RecommendationFactor.rating]) {
          expect(learned[RecommendationFactor.distance], greaterThan(learned[other] + 0.3), reason: other.name);
        }
      });

      test('one who goes by ratings weighs them more (seed $seed)', () {
        final learned = _simulate((p) => p.rating, seed: seed);
        expect(learned[RecommendationFactor.rating], greaterThan(1.5));
        expect(learned[RecommendationFactor.rating], greaterThan(learned[RecommendationFactor.distance] + 0.3));
      });
    }

    test('what was learned changes which listing comes first', () {
      final listings = [_p('near', km: 1, rating: 2.5), _p('rated', km: 4, rating: 5)];
      String first(LearnedWeights weights) =>
          computeRecommendations(_student, listings, learned: weights, now: _now).first.propertyId;

      expect(first(LearnedWeights.none), 'rated');
      expect(first(_simulate((p) => -p.distanceKm)), 'near');
    });
  });

  group('weights', () {
    test('nothing moves before the minimum number of actions, and skips are not actions', () {
      var weights = LearnedWeights.none;
      for (var i = 0; i < 20; i++) {
        weights = weights.learn(LearnedAction.skipped, near).$1;
      }
      expect(weights.actions, 0);
      for (var i = 1; i < LearnedWeights.minimumActions; i++) {
        weights = weights.learn(LearnedAction.opened, near).$1;
        expect([for (final f in RecommendationFactor.values) weights[f]], everyElement(1));
      }
      weights = weights.learn(LearnedAction.requested, near).$1;
      expect(weights[RecommendationFactor.distance], isNot(1));
    });

    test('actions raise what the listing scores high on, rejections lower it', () {
      LearnedWeights many(LearnedAction action) {
        var weights = LearnedWeights.none;
        for (var i = 0; i < LearnedWeights.minimumActions; i++) {
          weights = weights.learn(LearnedAction.opened, const {}).$1;
        }
        return weights.learn(action, near).$1;
      }

      for (final action in [LearnedAction.opened, LearnedAction.saved, LearnedAction.requested]) {
        expect(many(action)[RecommendationFactor.distance], greaterThan(1), reason: action.name);
      }
      for (final action in [LearnedAction.skipped, LearnedAction.notInterested]) {
        expect(many(action)[RecommendationFactor.distance], lessThan(1), reason: action.name);
      }
      expect(many(LearnedAction.requested)[RecommendationFactor.distance],
          greaterThan(many(LearnedAction.opened)[RecommendationFactor.distance]));
    });

    test('stay between half and twice the starting value, however much is done', () {
      var weights = LearnedWeights.none;
      for (var i = 0; i < 500; i++) {
        weights = weights.learn(LearnedAction.requested, near).$1;
      }
      expect(weights[RecommendationFactor.distance], closeTo(2, 1e-9));
      expect(weights[RecommendationFactor.rating], closeTo(0.5, 1e-9));
      for (var i = 0; i < 500; i++) {
        weights = weights.learn(LearnedAction.notInterested, near).$1;
      }
      expect(weights[RecommendationFactor.distance], closeTo(0.5, 1e-9));
      expect(weights[RecommendationFactor.rating], closeTo(2, 1e-9));
      expect(weights[RecommendationFactor.price], 1);
    });

    test('a step can be taken back', () {
      var weights = LearnedWeights.none;
      for (var i = 0; i < 7; i++) {
        weights = weights.learn(LearnedAction.opened, near).$1;
      }
      final (after, step) = weights.learn(LearnedAction.notInterested, near);
      final back = after.undo(LearnedAction.notInterested, step);
      expect(back.actions, weights.actions);
      expect(back[RecommendationFactor.distance], closeTo(weights[RecommendationFactor.distance], 1e-9));
    });

    test('are kept as JSON, and what cannot be read is left out', () {
      var weights = LearnedWeights.none;
      for (var i = 0; i < 7; i++) {
        weights = weights.learn(LearnedAction.opened, near).$1;
      }
      final read = LearnedWeights.fromMap(weights.toMap());
      expect(read.actions, 7);
      expect(read[RecommendationFactor.distance], weights[RecommendationFactor.distance]);

      final odd = LearnedWeights.fromMap({
        'actions': 9,
        'logs': {'distance': 50, 'rating': 'high', 'unknown': 1},
      });
      expect(odd[RecommendationFactor.distance], 2);
      expect(odd[RecommendationFactor.rating], 1);
      expect(LearnedWeights.fromMap('no').isEmpty, isTrue);
    });

    test('a listing is compared with the others, hidden ones aside', () {
      final close = _p('close', km: 0.1);
      final advantage = factorAdvantage(_student, close, [close, _p('far', km: 5), _p('gone', km: 0, hidden: true)]);
      expect(advantage[RecommendationFactor.distance], greaterThan(0.5));
      expect(advantage[RecommendationFactor.rating], 0);
      expect(factorAdvantage(_student, close, [close]), isEmpty);
    });
  });

  group('appeal across students', () {
    test('requests count far more than saves, and views alone count against', () {
      final unseen = listingAppeal(_p('a'));
      final saved = listingAppeal(_p('b', views: 100, saves: 20));
      final asked = listingAppeal(_p('c', views: 100, requests: 20));
      final ignored = listingAppeal(_p('d', views: 500));
      expect(asked, greaterThan(saved + 0.3));
      expect(asked, greaterThan(unseen));
      expect(ignored, lessThan(unseen));
    });

    test('a few views say little', () {
      final one = listingAppeal(_p('a', views: 1, requests: 1));
      final many = listingAppeal(_p('b', views: 200, requests: 20));
      expect(one, lessThan(listingAppeal(_p('e', views: 10, requests: 10))));
      expect(many, greaterThan(listingAppeal(_p('f', views: 200, requests: 2))));
      // One request in one view moves a listing only a little from the usual level.
      expect(one - listingAppeal(_p('c')), lessThan(0.6));
      expect(listingAppeal(_p('d', views: 0, requests: 9, saves: 9)), inInclusiveRange(0, 1));
    });
  });

  group('recommendations while learning', () {
    final old = [for (var i = 0; i < 4; i++) _p('old$i', rating: 4.9, km: 0.2)];
    final fresh = _p('new', rating: 3, km: 1.5, created: _now.subtract(const Duration(days: 2)));
    List<String> ids(List<Property> listings, {LearnedWeights? learned}) => [
          for (final r in computeRecommendations(_student, listings, learned: learned, now: _now)) r.propertyId,
        ];

    test('a place is kept for a new listing', () {
      final recs = computeRecommendations(_student, [...old, fresh], learned: LearnedWeights.none, now: _now);
      expect(recs, hasLength(3));
      expect(recs.last.propertyId, 'new');
      expect(recs.last.reasons.first.kind, RecommendationReasonKind.newListing);
    });

    test('but not for an old one, or a new one that fits far worse', () {
      final stale = _p('new', rating: 3, km: 1.5, created: _now.subtract(const Duration(days: 15)));
      expect(ids([...old, stale], learned: LearnedWeights.none), isNot(contains('new')));
      final poor = _p('new', rent: 40000, km: 30, rating: 1, uni: 'Ain Shams University', created: _now);
      expect(ids([...old, poor], learned: LearnedWeights.none), isNot(contains('new')));
    });

    test('a queue keeps a place in every run of a page, and starts the same however long it is', () {
      final many = [
        for (var i = 0; i < 12; i++) _p('old$i', rating: 4.5, km: 1, created: DateTime(2026, 1, 1)),
        for (var i = 0; i < 3; i++) _p('new$i', rating: 3, km: 1.5, created: _now.subtract(Duration(days: i + 1))),
      ];
      List<String> queue(int limit) => [
            for (final r in computeRecommendations(_student, many,
                limit: limit, page: 3, learned: LearnedWeights.none, now: _now))
              r.propertyId,
          ];
      final all = queue(many.length);
      expect(all.toSet(), hasLength(many.length));
      // One new listing in each of the first three runs.
      for (var run = 0; run < 3; run++) {
        expect(all.sublist(run * 3, run * 3 + 3).where((id) => id.startsWith('new')), hasLength(1), reason: '$all');
      }
      for (final limit in [1, 3, 4, 7, 10]) {
        expect(queue(limit), all.sublist(0, limit));
      }
    });

    test('with learning off the rules are those without it', () {
      expect(ids([...old, fresh]), isNot(contains('new')));
      final asked = _p('asked', views: 100, requests: 50);
      final plain = _p('plain', views: 100);
      final off = computeRecommendations(_student, [plain, asked]);
      expect(off.first.matchScore, off.last.matchScore);
      final on = computeRecommendations(_student, [plain, asked], learned: LearnedWeights.none, now: _now);
      expect(on.first.propertyId, 'asked');
      expect(on.first.matchScore, greaterThan(on.last.matchScore));
    });

    test('hidden listings never appear, however well they fit', () {
      final hidden = _p('hidden', rating: 5, km: 0, requests: 50, views: 50, created: _now, hidden: true);
      var learned = LearnedWeights.none;
      for (var i = 0; i < 100; i++) {
        learned = learned.learn(LearnedAction.requested, {RecommendationFactor.distance: 1}).$1;
      }
      for (final weights in [null, learned]) {
        expect(ids([hidden, ...old], learned: weights), isNot(contains('hidden')));
        expect(ids([hidden], learned: weights), isEmpty);
      }
    });
  });
}
