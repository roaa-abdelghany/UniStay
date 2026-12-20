/// "Smart Recommendations": a small content-based recommender that runs on the device.
///
/// No model, service or key is involved. It learns a [TasteProfile] from the listings a student
/// has viewed, saved and asked to visit, matches their recent searches, and combines that with
/// what they declared (budget, campus, preferred type). Every score can be traced back to the
/// weights in this file. With learning on, each student's [LearnedWeights] scale those starting
/// weights, listings are also judged by what other students did after seeing them (see
/// [listingAppeal]), and new listings keep a place.
library;

import 'dart:math' as math;

import '../catalog.dart';
import '../enums.dart';
import '../models/filter_state.dart';
import '../models/property.dart';
import '../models/user_profile.dart';
import 'filter_fit.dart';
import 'recommendation_learning.dart';
import 'text_tokens.dart';

/// Kinds of reason a recommendation can give. The app words each kind in the current language.
enum RecommendationReasonKind {
  budget,
  nearUniversity,
  nearCampus,
  recentSearch,
  similarSaved,
  similarViewed,
  preferredType,
  topRated,
  available,
  newListing,

  /// How many of the filters the student set the listing meets (all of them, or some).
  matchesFilters,
}

/// One reason behind a recommendation, kept as data (not wording) so it can be translated.
class RecommendationReason {
  const RecommendationReason(this.kind,
      {this.university = '', this.km = '', this.rating = '', this.met = 0, this.total = 0});

  final RecommendationReasonKind kind;

  /// Stored university name, for [RecommendationReasonKind.nearUniversity].
  final String university;

  /// Distance text (`0.6`), for [RecommendationReasonKind.nearCampus].
  final String km;

  /// Rating text (`4.5`), for [RecommendationReasonKind.topRated].
  final String rating;

  /// Filters met and filters set, for [RecommendationReasonKind.matchesFilters].
  final int met;
  final int total;

  /// The English wording the domain always produced.
  String get english => switch (kind) {
        RecommendationReasonKind.budget => 'Fits your monthly budget',
        RecommendationReasonKind.nearUniversity => 'Near ${university.split(',').first}',
        RecommendationReasonKind.nearCampus => '$km km from campus',
        RecommendationReasonKind.recentSearch => 'Matches your recent search',
        RecommendationReasonKind.similarSaved => 'Like places you saved',
        RecommendationReasonKind.similarViewed => 'Like places you viewed',
        RecommendationReasonKind.preferredType => 'Your preferred type',
        RecommendationReasonKind.topRated => 'Top rated ($rating★) student housing',
        RecommendationReasonKind.available => 'Available student housing',
        RecommendationReasonKind.newListing => 'New on UniStay',
        RecommendationReasonKind.matchesFilters =>
          met >= total ? 'Matches all your filters' : 'Matches $met of $total of your filters',
      };
}

class AIRecommendation {
  const AIRecommendation({
    required this.propertyId,
    required this.matchScore,
    required this.reason,
    this.reasons = const [],
  });

  final String propertyId;

  /// How well the listing fits, 0 to 100. Not inflated: a poor fit scores low.
  final int matchScore;

  /// English wording of [reasons], joined with ` • `.
  final String reason;

  /// The reasons shown for this listing (at most three), in display order. Empty only when built by hand.
  final List<RecommendationReason> reasons;
}

/// How much each action says about what a student wants.
abstract final class InterestWeights {
  /// Asking to visit or book is the strongest signal.
  static const requested = 5.0;
  static const saved = 4.0;

  /// The most recent view; each older one counts [viewDecay] times the one before.
  static const viewed = 2.0;
  static const viewDecay = 0.85;

  /// Evidence at which behaviour counts fully; below it, declared preferences matter more.
  static const fullConfidence = 12.0;
}

/// What a student's behaviour says about the listings they like.
class TasteProfile {
  const TasteProfile({
    this.evidence = 0,
    this.types = const {},
    this.universities = const {},
    this.areas = const {},
    this.amenities = const {},
    this.rent = 0,
  });

  /// Total weight of the interactions the profile was learned from.
  final double evidence;

  /// Share (0 to 1) of that weight per type, university, area (lower case) and amenity.
  final Map<PropertyType, double> types;
  final Map<String, double> universities;
  final Map<String, double> areas;
  final Map<String, double> amenities;

  /// Weighted average monthly rent of the liked listings.
  final double rent;

  bool get isEmpty => evidence <= 0;

  /// 0 with no behaviour, 1 once there is enough of it.
  double get confidence => math.min(1, evidence / InterestWeights.fullConfidence);

  /// How closely [p] resembles what the student has shown interest in, 0 to 1. [learned] changes
  /// how much each side of the resemblance counts.
  double similarity(Property p, [LearnedWeights learned = LearnedWeights.none]) {
    if (isEmpty) return 0;
    final type = 0.25 * learned[RecommendationFactor.type];
    final campus = 0.20 * learned[RecommendationFactor.campus];
    final area = 0.15 * learned[RecommendationFactor.distance];
    final amenity = 0.15 * learned[RecommendationFactor.amenities];
    final price = 0.25 * learned[RecommendationFactor.price];
    final sum = type * typeShare(p) +
        campus * universityShare(p) +
        area * _relative(areas, p.area.toLowerCase()) +
        amenity * amenityShare(p) +
        price * priceCloseness(p);
    return learned.active ? sum / (type + campus + area + amenity + price) : sum;
  }

  static double _relative<K>(Map<K, double> shares, K key) {
    if (shares.isEmpty) return 0;
    return (shares[key] ?? 0) / shares.values.reduce(math.max);
  }

  /// How usual [p]'s type and university are among the liked listings, 1 for the most usual.
  double typeShare(Property p) => _relative(types, p.type);
  double universityShare(Property p) => _relative(universities, p.university);

  /// The average share of the liked listings that have each of [p]'s amenities.
  double amenityShare(Property p) => p.amenities.isEmpty
      ? 0
      : p.amenities.map((a) => amenities[a] ?? 0).reduce((a, b) => a + b) / p.amenities.length;

  /// 1 at the liked listings' usual rent, falling as [p]'s rent moves away from it.
  double priceCloseness(Property p) {
    final spread = math.max(rent * 0.3, 1);
    return math.exp(-math.pow((p.monthlyRent - rent) / spread, 2).toDouble());
  }
}

/// How strongly each listing the student touched counts, by listing id.
Map<String, double> interestWeights(UserProfile? user, Set<String> requested) {
  final weights = <String, double>{};
  void add(String id, double w) => weights[id] = (weights[id] ?? 0) + w;
  for (final id in requested) {
    add(id, InterestWeights.requested);
  }
  for (final id in user?.favorites ?? const <String>[]) {
    add(id, InterestWeights.saved);
  }
  final viewed = user?.recentlyViewed ?? const <String>[];
  for (var i = 0; i < viewed.length; i++) {
    add(viewed[i], InterestWeights.viewed * math.pow(InterestWeights.viewDecay, i));
  }
  return weights;
}

/// Learns a [TasteProfile] from the listings in [known] that carry a weight.
TasteProfile learnTaste(Map<String, double> weights, Iterable<Property> known) {
  var total = 0.0;
  var rent = 0.0;
  final types = <PropertyType, double>{};
  final universities = <String, double>{};
  final areas = <String, double>{};
  final amenities = <String, double>{};
  final seen = <String>{};
  for (final p in known) {
    final w = weights[p.id];
    if (w == null || !seen.add(p.id)) continue;
    total += w;
    rent += w * p.monthlyRent;
    types[p.type] = (types[p.type] ?? 0) + w;
    universities[p.university] = (universities[p.university] ?? 0) + w;
    final area = p.area.toLowerCase();
    if (area.isNotEmpty) areas[area] = (areas[area] ?? 0) + w;
    for (final a in p.amenities.toSet()) {
      amenities[a] = (amenities[a] ?? 0) + w;
    }
  }
  if (total <= 0) return const TasteProfile();
  Map<K, double> share<K>(Map<K, double> m) => m.map((k, v) => MapEntry(k, v / total));
  return TasteProfile(
    evidence: total,
    types: share(types),
    universities: share(universities),
    areas: share(areas),
    amenities: share(amenities),
    rent: rent / total,
  );
}

/// How well [p] answers the recent searches (newest first), 0 to 1. Newer searches count more.
double searchMatch(Property p, List<String> searches) {
  if (searches.isEmpty) return 0;
  // Both spellings, so that a word typed with or without its Arabic article is found.
  final words = {
    for (final w in wordsOf([p.title, p.area, p.address, p.university, p.type.label, ...p.amenities].join(' ')))
      ...[w.folded, w.stem],
  };
  var best = 0.0;
  var recency = 1.0;
  for (final search in searches) {
    final wanted = [
      for (final w in wordsOf(search))
        if (w.stem.length > 1 && !isFillerWord(w)) w.stem,
    ];
    if (wanted.isEmpty) continue;
    final found = wanted.where((t) => words.any((w) => w.startsWith(t))).length;
    best = math.max(best, recency * found / wanted.length);
    recency *= 0.8;
  }
  return best;
}

/// How strongly the students who saw a listing went on to act on it, 0 to 1: the share that saved
/// it and, counting far more, the share that asked to visit or book it. From the listing's own
/// totals only. Each rate is smoothed towards the usual one, so a few views say little and a
/// listing nobody has seen yet stands at the usual level.
double listingAppeal(Property p) {
  const priorViews = 25.0;
  double score(int count, double usual) {
    final acted = math.max(count, 0);
    final seen = math.max(math.max(p.views, acted), 0);
    final rate = (acted + usual * priorViews) / (seen + priorViews);
    // Three times the usual rate or more counts in full.
    return math.min(1, rate / (3 * usual));
  }

  return 0.15 * score(p.favoritesCount, 0.08) + 0.85 * score(p.requestsCount, 0.02);
}

/// How long a listing counts as new, and so may take a reserved place.
const newListingAge = Duration(days: 14);

/// How many of [limit] recommendations are kept for new listings while learning is on.
int placesForNew(int limit) => limit < 2 ? 0 : math.max(1, limit ~/ 3);

/// What a student said about the listings they want, as the scoring reads it.
class _Wants {
  _Wants(UserProfile? user)
      : budget = user?.budget ?? 4200,
        university = user?.university ?? Catalog.defaultUniversity,
        preferredType = user?.preferredType,
        searches = [
          for (final s in user?.recentSearches ?? const <String>[])
            if (s.trim().isNotEmpty) s,
        ];

  final int budget;
  final String university;
  final PropertyType? preferredType;
  final List<String> searches;

  bool get hasBudget => budget > UserProfile.noBudget;
  bool get anyCampus => university == Catalog.allUniversities;

  /// From the student's campus, whichever university the listing is listed for.
  double? km(Property p) => anyCampus ? p.distanceKm : p.distanceTo(university);

  double budgetFit(Property p) {
    final over = (p.monthlyRent - budget) / math.max(budget * 0.3, 1);
    return p.monthlyRent <= budget ? 1.0 : math.max(0.0, 1 - over);
  }

  double sameCampus(Property p) => anyCampus || p.university == university ? 1 : 0;
}

double _proximity(double km) => 1 / (1 + math.max(km, 0));

/// A rating from few reviews is pulled towards the middle, so one 5★ does not beat many 4★.
double _rating(Property p) =>
    (((p.rating * p.reviewCount + 3.5 * 3) / (p.reviewCount + 3) - 1) / 4).clamp(0.0, 1.0);

double _popularity(Property p) => math.min(1.0, math.log(1 + p.views + 3 * p.favoritesCount) / math.log(100));

/// What [p] scores, 0 to 1, on each factor that says something about this student.
Map<RecommendationFactor, double> _factorValues(_Wants wants, TasteProfile taste, Property p) {
  final known = !taste.isEmpty;
  final km = wants.km(p);
  // Without a declared budget, campus or type, what the student has liked stands in for it.
  return {
    if (wants.hasBudget)
      RecommendationFactor.price: wants.budgetFit(p)
    else if (known)
      RecommendationFactor.price: taste.priceCloseness(p),
    if (!wants.anyCampus)
      RecommendationFactor.campus: wants.sameCampus(p)
    else if (known)
      RecommendationFactor.campus: taste.universityShare(p),
    if (km != null) RecommendationFactor.distance: _proximity(km),
    if (wants.preferredType != null)
      RecommendationFactor.type: p.type == wants.preferredType ? 1 : 0
    else if (known)
      RecommendationFactor.type: taste.typeShare(p),
    if (known) RecommendationFactor.amenities: taste.amenityShare(p),
    RecommendationFactor.rating: _rating(p),
    RecommendationFactor.popularity: listingAppeal(p),
    if (known) RecommendationFactor.taste: taste.similarity(p),
    if (wants.searches.isNotEmpty) RecommendationFactor.search: searchMatch(p, wants.searches),
  };
}

/// How far [listing] scores above the average of the listings it stands [among] on each factor, -1
/// to 1: what [LearnedWeights.learn] learns from. Empty when there is nothing to compare it with.
///
/// [history] and [requested] are as for [computeRecommendations]. The listing itself is left out of
/// what the student has liked, so that acting on it does not count as resembling it.
Map<RecommendationFactor, double> factorAdvantage(
  UserProfile? user,
  Property listing,
  Iterable<Property> among, {
  Iterable<Property> history = const [],
  Set<String> requested = const {},
}) {
  final wants = _Wants(user);
  final others = <String, Property>{
    for (final p in among)
      if (p.id != listing.id && !p.hiddenFromStudents) p.id: p,
  }.values.toList();
  if (others.isEmpty) return const {};
  final weights = interestWeights(user, requested)..remove(listing.id);
  final taste = learnTaste(weights, [...others, ...history]);
  final totals = <RecommendationFactor, (double, int)>{};
  for (final p in others) {
    for (final MapEntry(:key, :value) in _factorValues(wants, taste, p).entries) {
      final (sum, count) = totals[key] ?? (0.0, 0);
      totals[key] = (sum + value, count + 1);
    }
  }
  return {
    for (final MapEntry(:key, :value) in _factorValues(wants, taste, listing).entries)
      if (totals[key] case (final sum, final count)) key: value - sum / count,
  };
}

/// The top [limit] listings of [properties] for [user].
///
/// [history] holds listings the student touched that may not be among the candidates; [requested]
/// is the ids they asked to visit or book. Listings they already saved or requested are only
/// recommended when there is nothing else to show. Those in [notInterested] are never recommended,
/// nor are hidden ones; the caller leaves out those of blocked landlords. Without a declared budget,
/// the rent says nothing about the fit.
///
/// [learned] is null while learning is off. Otherwise it scales the starting weights, popularity is
/// read as [listingAppeal], and [placesForNew] places go to listings no older than [newListingAge]
/// at [now] that fit at least half as well as the best.
///
/// [filters] are the filters the student set in the app. A listing is judged by how many of them it meets (see
/// [filterFit]): one that meets them all and the university comes first, and when none does, the ones that meet the
/// most come first, so the match shown is the closest there is. [filterCampus] is the campus a distance is measured
/// from when the filters name none.
///
/// [page] is for a queue shown a few at a time: places are then kept for new listings in every run
/// of [page] recommendations, not once among all [limit], and the first ones come out the same
/// however large the [limit] is.
List<AIRecommendation> computeRecommendations(
  UserProfile? user,
  List<Property> properties, {
  int limit = 3,
  int? page,
  Iterable<Property> history = const [],
  Set<String> requested = const {},
  Set<String> notInterested = const {},
  LearnedWeights? learned,
  DateTime? now,
  FilterState? filters,
  String? filterCampus,
}) {
  final wants = _Wants(user);
  final budget = wants.budget;
  final hasBudget = wants.hasBudget;
  final uni = wants.university;
  final anyCampus = wants.anyCampus;
  final gender = user?.preferredGender ?? GenderPref.any;
  final searches = wants.searches;
  final favourites = (user?.favorites ?? const <String>[]).toSet();
  final times = learned ?? LearnedWeights.none;
  final newSince = learned == null ? null : (now ?? DateTime.now()).subtract(newListingAge).millisecondsSinceEpoch;

  final all = [...properties, ...history];
  final weights = interestWeights(user, requested);
  final taste = learnTaste(weights, all);
  final saved = learnTaste({for (final id in favourites) id: InterestWeights.saved}, all);

  final scored = <_Scored>[];
  final ids = <String>{};
  for (final p in properties) {
    if (!ids.add(p.id) || p.hiddenFromStudents || notInterested.contains(p.id)) continue;
    if (p.availability == AvailabilityStatus.fullyBooked) continue;
    // A listing restricted to the other gender is not a match at all.
    if (gender != GenderPref.any && p.gender != GenderPref.any && p.gender != gender) continue;

    final km = wants.km(p);
    final search = searchMatch(p, searches);
    final similarity = taste.similarity(p);
    final fit = filters == null ? FilterFit.none : filterFit(filters, p, campus: filterCampus ?? uni);

    // (weight, value) pairs; only the signals that apply take part, so the result stays 0 to 1.
    // The numbers are each factor's starting weight.
    final parts = <(double, double)>[
      if (hasBudget) (0.26 * times[RecommendationFactor.price], wants.budgetFit(p)),
      if (!anyCampus) (0.18 * times[RecommendationFactor.campus], wants.sameCampus(p)),
      (0.10 * times[RecommendationFactor.distance], km == null ? 0.0 : _proximity(km)),
      if (wants.preferredType != null)
        (0.08 * times[RecommendationFactor.type], p.type == wants.preferredType ? 1 : 0),
      (0.08 * times[RecommendationFactor.rating], _rating(p)),
      if (learned == null)
        (0.04, _popularity(p))
      else
        (0.10 * times[RecommendationFactor.popularity], listingAppeal(p)),
      if (!taste.isEmpty)
        (0.40 * taste.confidence * times[RecommendationFactor.taste], taste.similarity(p, times)),
      if (searches.isNotEmpty) (0.18 * times[RecommendationFactor.search], search),
      // What the student asked for with the filters weighs more than anything learned about them.
      if (fit.active) (1.4, fit.ratio),
    ];
    final weight = parts.fold<double>(0, (sum, x) => sum + x.$1);
    final score = parts.fold<double>(0, (sum, x) => sum + x.$1 * x.$2) / weight;
    final isNew = newSince != null && p.createdAt > 0 && p.createdAt >= newSince;

    final reasons = <RecommendationReason>[
      if (fit.active)
        RecommendationReason(RecommendationReasonKind.matchesFilters, met: fit.wholeMet, total: fit.total),
      if (isNew) const RecommendationReason(RecommendationReasonKind.newListing),
      if (search >= 0.5) const RecommendationReason(RecommendationReasonKind.recentSearch),
      if (!favourites.contains(p.id) && !saved.isEmpty && saved.similarity(p) >= 0.55)
        const RecommendationReason(RecommendationReasonKind.similarSaved)
      else if (!taste.isEmpty && similarity >= 0.6)
        const RecommendationReason(RecommendationReasonKind.similarViewed),
      if (hasBudget && p.monthlyRent <= budget) const RecommendationReason(RecommendationReasonKind.budget),
      if (!anyCampus && p.university == uni)
        RecommendationReason(RecommendationReasonKind.nearUniversity, university: uni),
      if (wants.preferredType != null && p.type == wants.preferredType)
        const RecommendationReason(RecommendationReasonKind.preferredType),
      if (km != null && km <= 1.0) RecommendationReason(RecommendationReasonKind.nearCampus, km: _km(km)),
    ];
    final shown = reasons.isEmpty
        ? [
            p.rating > 0
                ? RecommendationReason(RecommendationReasonKind.topRated, rating: p.rating.toStringAsFixed(1))
                : const RecommendationReason(RecommendationReasonKind.available),
          ]
        : reasons.take(3).toList();

    scored.add(_Scored(p, score, favourites.contains(p.id) || requested.contains(p.id), isNew, shown, fit.exact));
  }

  return _pick(scored, limit, page: page, forNew: learned == null ? 0 : placesForNew(page ?? limit));
}

class _Scored {
  const _Scored(this.property, this.score, this.alreadyChosen, this.isNew, this.reasons, this.fitsAll);

  final Property property;
  final double score;
  final bool alreadyChosen;
  final bool isNew;
  final List<RecommendationReason> reasons;

  /// Meets every filter the student set (true when none is set).
  final bool fitsAll;
}

/// Takes the best listings one at a time, new ones before those already chosen, marking down a
/// listing that repeats a landlord or area already picked so the list stays varied. The last places
/// (of the whole list, or of each run of [page]) go to new listings until [forNew] are among them,
/// as far as there are suitable ones.
List<AIRecommendation> _pick(List<_Scored> scored, int limit, {required int forNew, int? page}) {
  final left = [...scored];
  // A new listing that fits far worse than the rest gets no place for being new.
  final floor = scored.fold<double>(0, (best, s) => math.max(best, s.score)) / 2;
  bool suits(_Scored s) => s.isNew && !s.alreadyChosen && s.score >= floor;
  final picked = <_Scored>[];
  // How many of those picked each landlord and area has.
  final landlords = <String, int>{};
  final areas = <String, int>{};
  double adjusted(_Scored s) =>
      s.score - 0.05 * (landlords[s.property.landlordId] ?? 0) - 0.03 * (areas[s.property.area] ?? 0);

  // The order the listings are taken in: a total order (the id breaks every tie), so the first one
  // in it can be found with one pass instead of sorting everything again after each pick.
  int before(_Scored a, _Scored b) {
    if (a.alreadyChosen != b.alreadyChosen) return a.alreadyChosen ? 1 : -1;
    // The ones that meet every filter come before those that meet only some.
    if (a.fitsAll != b.fitsAll) return a.fitsAll ? -1 : 1;
    final byScore = adjusted(b).compareTo(adjusted(a));
    if (byScore != 0) return byScore;
    final byRating = b.property.rating.compareTo(a.property.rating);
    return byRating != 0 ? byRating : a.property.id.compareTo(b.property.id);
  }

  while (picked.length < limit && left.isNotEmpty) {
    var next = 0;
    for (var i = 1; i < left.length; i++) {
      if (before(left[i], left[next]) < 0) next = i;
    }
    final start = page == null ? 0 : picked.length - picked.length % page;
    final end = page == null ? limit : start + page;
    if (end - picked.length <= forNew - picked.skip(start).where((x) => x.isNew).length) {
      // The first suitable listing in that order, or the first one when none is suitable.
      var suitable = -1;
      for (var i = 0; i < left.length; i++) {
        if (suits(left[i]) && (suitable < 0 || before(left[i], left[suitable]) < 0)) suitable = i;
      }
      if (suitable >= 0) next = suitable;
    }
    final chosen = left.removeAt(next);
    picked.add(chosen);
    landlords.update(chosen.property.landlordId, (n) => n + 1, ifAbsent: () => 1);
    areas.update(chosen.property.area, (n) => n + 1, ifAbsent: () => 1);
  }

  return [
    for (final s in picked)
      AIRecommendation(
        propertyId: s.property.id,
        matchScore: (s.score * 100).round().clamp(0, 100),
        reason: s.reasons.map((r) => r.english).join(' • '),
        reasons: s.reasons,
      ),
  ];
}

String _km(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';
