/// How well a listing answers the filters a student set (university, rent, type, gender, furnished, rooms,
/// distance, facilities and nearby services), as a share. Used by the recommendations: a listing that meets all of
/// them comes first, and when none does, the ones that meet the most of them come first, each with its match.
library;

import 'dart:math' as math;

import '../enums.dart';
import '../models/filter_state.dart';
import '../models/property.dart';

/// What a listing meets of the filters that are set.
class FilterFit {
  const FilterFit({required this.met, required this.total});

  /// No filter is set: nothing to meet.
  static const none = FilterFit(met: 0, total: 0);

  /// How much of the [total] filters are met. A rent a little over the limit counts for most of it, so the sum
  /// is not always a whole number.
  final double met;

  /// How many filters are set.
  final int total;

  bool get active => total > 0;

  /// 0 to 1; 1 when there is nothing to meet.
  double get ratio => total == 0 ? 1 : (met / total).clamp(0.0, 1.0);

  /// Every set filter is met in full.
  bool get exact => total == 0 || met >= total - 1e-9;

  /// How many filters are met in full, for the words "3 of 4".
  int get wholeMet => math.min(total, met.floor());
}

/// How closely [p] answers [filters]. [campus] is the campus the distance is measured from when the filters do not
/// name one (the listing's own university otherwise).
FilterFit filterFit(FilterState filters, Property p, {String? campus}) {
  var total = 0;
  var met = 0.0;
  void check(double value) {
    total++;
    met += value;
  }

  // Closeness of a number to the range it should be in: 1 inside, falling to 0 at [slack] away.
  double near(num value, num low, num high, num slack) {
    if (value >= low && value <= high) return 1;
    final gap = value < low ? low - value : value - high;
    return math.max(0, 1 - gap / math.max(slack, 1));
  }

  if (filters.university != 'All Universities') check(p.university == filters.university ? 1 : 0);

  final rentLimited = filters.minRent > 0 || filters.maxRent < FilterState.rentSliderMax;
  if (rentLimited) {
    final high = filters.maxRent < FilterState.rentSliderMax ? filters.maxRent : double.infinity;
    check(near(p.monthlyRent, filters.minRent, high, math.max(filters.maxRent * 0.3, 500)));
  }
  if (filters.type != null) check(p.type == filters.type ? 1 : 0);
  if (filters.gender != GenderPref.any) {
    check(p.gender == GenderPref.any || p.gender == filters.gender ? 1 : 0);
  }
  if (filters.furnished != FurnishedFilter.any) {
    check(p.furnished == (filters.furnished == FurnishedFilter.furnished) ? 1 : 0);
  }
  if (filters.minRooms > 1) check(p.rooms >= filters.minRooms ? 1 : 0);

  final limit = filters.distanceLimitKm;
  if (limit != null) {
    final from = filters.measureCampus ?? campus;
    final km = from == null || from == p.university ? p.distanceKm : (p.distanceTo(from) ?? p.distanceKm);
    check(near(km, 0, limit, math.max(limit, 1)));
  }
  if (filters.amenities.isNotEmpty) {
    final have = filters.amenities.where(p.amenities.contains).length;
    check(have / filters.amenities.length);
  }
  if (filters.near != null) check(p.nearbyServices.any((s) => s.type == filters.near) ? 1 : 0);

  return total == 0 ? FilterFit.none : FilterFit(met: met, total: total);
}
