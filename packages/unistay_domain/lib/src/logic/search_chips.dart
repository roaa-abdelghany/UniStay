/// The filters in place, one removable chip each, and those a submitted sentence sets.
library;

import '../catalog.dart';
import '../models/filter_state.dart';
import '../enums.dart';
import 'search_parser.dart';

enum SearchChipKind {
  university,
  type,
  gender,
  furnished,
  amenity,
  price,

  /// A walking time.
  walk,

  /// A walking time from a campus the sentence named: it sets the time, the campus distances are
  /// measured from and, to count listings of every university, the university filter.
  walkFrom,

  /// The largest distance.
  distance,

  /// The campus distances are measured from, while no limit names it.
  campus,
  rooms,
  near,

  /// The day a student wants to move in.
  moveIn,
}

/// One filter in place.
class SearchChip {
  const SearchChip(this.kind, [this.amenity = '']);

  final SearchChipKind kind;

  /// The amenity id of a [SearchChipKind.amenity] chip; otherwise empty.
  final String amenity;

  /// Whether [other] is a chip of the same filter.
  bool sameFilter(SearchChip other) {
    bool walks(SearchChipKind k) => k == SearchChipKind.walk || k == SearchChipKind.walkFrom;
    return this == other || (walks(kind) && walks(other.kind));
  }

  @override
  bool operator ==(Object other) =>
      other is SearchChip && other.kind == kind && other.amenity == amenity;

  @override
  int get hashCode => Object.hash(kind, amenity);

  @override
  String toString() => amenity.isEmpty ? kind.name : '${kind.name}:$amenity';
}

/// [base] with what [parsed] names set on it, and a chip for each of those filters. No chips means
/// the sentence named no filter.
({FilterState filters, List<SearchChip> chips}) applyParsedSearch(ParsedSearch parsed, FilterState base) {
  var filters = base;
  final chips = <SearchChip>[];
  void set(SearchChip chip, FilterState next) {
    filters = next;
    chips.add(chip);
  }

  final minutes = parsed.walkMinutes;
  if (minutes != null) {
    // "From" a university asks for a distance, whichever university a listing is listed for.
    if (parsed.university != null) {
      set(
        const SearchChip(SearchChipKind.walkFrom),
        filters.copyWith(
            maxWalkMinutes: minutes, distanceFrom: parsed.university, university: Catalog.allUniversities),
      );
    } else {
      set(const SearchChip(SearchChipKind.walk), filters.copyWith(maxWalkMinutes: minutes));
    }
  } else if (parsed.university != null) {
    // Its own listings, measured from it: a campus chosen before for distances no longer applies.
    set(const SearchChip(SearchChipKind.university),
        filters.copyWith(university: parsed.university, clearDistanceFrom: true));
  }
  if (parsed.type != null) {
    set(const SearchChip(SearchChipKind.type), filters.copyWith(type: parsed.type));
  }
  if (parsed.gender != null) {
    set(const SearchChip(SearchChipKind.gender), filters.copyWith(gender: parsed.gender));
  }
  for (final id in parsed.amenities) {
    if (id == 'Furnished') {
      // The furnishing filter, which also finds a listing that is furnished without the amenity.
      set(const SearchChip(SearchChipKind.furnished),
          filters.copyWith(furnished: FurnishedFilter.furnished));
    } else {
      set(SearchChip(SearchChipKind.amenity, id), filters.copyWith(amenities: {...filters.amenities, id}.toList()));
    }
  }
  if (parsed.minRent != null || parsed.maxRent != null) {
    // The whole range is replaced. A maximum at the top of the rent slider means no cap, as in
    // the filters.
    set(
      const SearchChip(SearchChipKind.price),
      filters.copyWith(
        minRent: parsed.minRent ?? 0,
        maxRent: (parsed.maxRent ?? FilterState.rentSliderMax).clamp(0, FilterState.rentSliderMax),
      ),
    );
  }
  return (filters: filters, chips: chips);
}

/// [current] with the filter of [chip] as it is in [before].
FilterState revertSearchChip(FilterState current, FilterState before, SearchChip chip) =>
    switch (chip.kind) {
      // With the campus distances were measured from, where choosing the university cleared it.
      SearchChipKind.university => current.copyWith(
          university: before.university,
          distanceFrom: current.distanceFrom == null ? before.distanceFrom : null),
      SearchChipKind.type => current.copyWith(type: before.type, clearType: before.type == null),
      SearchChipKind.gender => current.copyWith(gender: before.gender),
      SearchChipKind.furnished => current.copyWith(furnished: before.furnished),
      SearchChipKind.amenity => current.copyWith(amenities: [
          ...current.amenities.where((a) => a != chip.amenity),
          if (before.amenities.contains(chip.amenity)) chip.amenity,
        ]),
      SearchChipKind.price => current.copyWith(minRent: before.minRent, maxRent: before.maxRent),
      SearchChipKind.walk =>
        current.copyWith(maxWalkMinutes: before.maxWalkMinutes, clearMaxWalk: before.maxWalkMinutes == null),
      SearchChipKind.walkFrom => revertSearchChip(
          revertSearchChip(current, before, const SearchChip(SearchChipKind.walk)),
          before,
          const SearchChip(SearchChipKind.campus),
        ).copyWith(university: before.university),
      SearchChipKind.distance => current.copyWith(maxDistance: before.maxDistance),
      SearchChipKind.campus =>
        current.copyWith(distanceFrom: before.distanceFrom, clearDistanceFrom: before.distanceFrom == null),
      SearchChipKind.rooms => current.copyWith(minRooms: before.minRooms),
      SearchChipKind.near => current.copyWith(near: before.near, clearNear: before.near == null),
      SearchChipKind.moveIn => current.copyWith(moveIn: before.moveIn, clearMoveIn: before.moveIn == null),
    };

/// Whether the filter of [chip] differs between [a] and [b].
bool searchChipDiffers(FilterState a, FilterState b, SearchChip chip) => switch (chip.kind) {
      SearchChipKind.university => a.university != b.university,
      SearchChipKind.type => a.type != b.type,
      SearchChipKind.gender => a.gender != b.gender,
      SearchChipKind.furnished => a.furnished != b.furnished,
      SearchChipKind.amenity => a.amenities.contains(chip.amenity) != b.amenities.contains(chip.amenity),
      SearchChipKind.price => a.minRent != b.minRent || a.maxRent != b.maxRent,
      SearchChipKind.walk => a.maxWalkMinutes != b.maxWalkMinutes,
      SearchChipKind.walkFrom => a.maxWalkMinutes != b.maxWalkMinutes ||
          a.distanceFrom != b.distanceFrom ||
          a.university != b.university,
      SearchChipKind.distance => a.maxDistance != b.maxDistance,
      SearchChipKind.campus => a.distanceFrom != b.distanceFrom,
      SearchChipKind.rooms => a.minRooms != b.minRooms,
      SearchChipKind.near => a.near != b.near,
      SearchChipKind.moveIn => a.moveIn != b.moveIn,
    };

/// A chip for every filter of [f] that narrows the results or says where distances are measured
/// from. The sort order is not a filter.
List<SearchChip> activeFilterChips(FilterState f) {
  final distance = f.maxDistance < FilterState.distanceSliderMax;
  return [
    if (f.university != Catalog.allUniversities) const SearchChip(SearchChipKind.university),
    if (f.maxWalkMinutes != null) const SearchChip(SearchChipKind.walk),
    if (distance) const SearchChip(SearchChipKind.distance),
    if (f.distanceFrom != null && !distance && f.maxWalkMinutes == null)
      const SearchChip(SearchChipKind.campus),
    if (f.type != null) const SearchChip(SearchChipKind.type),
    if (f.gender != GenderPref.any) const SearchChip(SearchChipKind.gender),
    for (final id in f.amenities) SearchChip(SearchChipKind.amenity, id),
    if (f.furnished != FurnishedFilter.any) const SearchChip(SearchChipKind.furnished),
    if (f.minRooms > 1) const SearchChip(SearchChipKind.rooms),
    if (f.near != null) const SearchChip(SearchChipKind.near),
    if (f.moveIn != null) const SearchChip(SearchChipKind.moveIn),
    if (f.minRent > 0 || f.maxRent < FilterState.rentSliderMax) const SearchChip(SearchChipKind.price),
  ];
}

/// [after] without a campus that was left over once the last distance limit measured from it was
/// removed from [before].
FilterState dropUnusedCampus(FilterState before, FilterState after) {
  bool limited(FilterState f) => f.distanceLimitKm != null;
  return limited(before) && !limited(after) ? after.copyWith(clearDistanceFrom: true) : after;
}

/// [current] after the student removes [chip]: the filter goes back to what it was [before] the
/// sentence, or is cleared when the sentence only repeated it.
FilterState removeSearchChip(FilterState current, FilterState before, SearchChip chip) {
  final back = revertSearchChip(current, before, chip);
  return searchChipDiffers(current, back, chip)
      ? back
      : revertSearchChip(current, FilterState.defaults, chip);
}
