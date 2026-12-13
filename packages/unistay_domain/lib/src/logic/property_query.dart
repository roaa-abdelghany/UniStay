import '../catalog.dart';
import '../enums.dart';
import '../models/filter_state.dart';
import '../models/property.dart';
import 'geo.dart';
import 'text_tokens.dart';

/// Search + filter + sort, as the prototype's `filteredProperties`, with words compared in one
/// spelling (see `foldText`).
List<Property> queryProperties(
  List<Property> properties, {
  String search = '',
  FilterState filters = FilterState.defaults,
}) {
  final terms = [for (final w in searchTerms(search)) w.stem];
  final from = filters.distanceFrom;
  // From the chosen campus, or else from the listing's own; null when it cannot be known.
  double? kmOf(Property p) => from == null ? p.distanceKm : p.distanceTo(from);
  final list = properties.where((p) {
    if (filters.university != Catalog.allUniversities &&
        p.university != filters.university) {
      return false;
    }
    if (terms.isNotEmpty) {
      // Every term must appear (in any order) somewhere in the listing text. The text keeps its
      // articles, so a word typed with or without one is found.
      final hay = foldText('${p.title} ${p.address} ${p.area} ${p.university} ${p.type.label}');
      if (!terms.every(hay.contains)) return false;
    }
    final moveIn = filters.moveIn;
    if (moveIn != null && !p.isAvailableOn(moveIn)) return false;
    if (filters.near != null && !p.nearbyServices.any((s) => s.type == filters.near)) {
      return false;
    }
    if (p.monthlyRent < filters.minRent) return false;
    if (filters.maxRent < FilterState.rentSliderMax && p.monthlyRent > filters.maxRent) {
      return false;
    }
    if (filters.type != null && p.type != filters.type) return false;
    if (filters.gender != GenderPref.any &&
        p.gender != GenderPref.any &&
        p.gender != filters.gender) {
      return false;
    }
    if (filters.furnished == FurnishedFilter.furnished && !p.furnished) return false;
    if (filters.furnished == FurnishedFilter.unfurnished && p.furnished) return false;
    if (p.rooms < filters.minRooms) return false;
    if (filters.maxDistance < FilterState.distanceSliderMax) {
      final km = kmOf(p);
      if (km == null || km > filters.maxDistance) return false;
    }
    final walk = filters.maxWalkMinutes;
    if (walk != null) {
      final km = kmOf(p);
      if (km == null || walkingMinutes(km) > walk) return false;
    }
    if (filters.amenities.isNotEmpty &&
        !filters.amenities.every(p.amenities.contains)) {
      return false;
    }
    return true;
  }).toList();

  int cmp(Property a, Property b) {
    switch (filters.sortBy) {
      case SortBy.priceAsc:
        return a.monthlyRent.compareTo(b.monthlyRent);
      case SortBy.priceDesc:
        return b.monthlyRent.compareTo(a.monthlyRent);
      case SortBy.distance:
        // A distance that cannot be known comes last.
        return (kmOf(a) ?? double.infinity).compareTo(kmOf(b) ?? double.infinity);
      case SortBy.rating:
        return b.rating.compareTo(a.rating);
      case SortBy.newest:
        return b.createdAt.compareTo(a.createdAt);
      case SortBy.recommended:
        return (b.featured ? 1 : 0) - (a.featured ? 1 : 0);
    }
  }

  // Stable sort so equal items keep their original order (like JS Array.sort).
  final indexed = list.asMap().entries.toList()
    ..sort((x, y) {
      final c = cmp(x.value, y.value);
      return c != 0 ? c : x.key.compareTo(y.key);
    });
  return indexed.map((e) => e.value).toList();
}
