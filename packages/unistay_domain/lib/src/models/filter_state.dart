import 'dart:math' as math;

import '../catalog.dart';
import '../enums.dart';
import '../logic/geo.dart';
import 'property.dart';

class FilterState {
  const FilterState({
    this.university = Catalog.allUniversities,
    this.minRent = 0,
    this.maxRent = rentSliderMax,
    this.type,
    this.gender = GenderPref.any,
    this.furnished = FurnishedFilter.any,
    this.minRooms = 1,
    this.maxDistance = distanceSliderMax,
    this.amenities = const [],
    this.near,
    this.sortBy = SortBy.recommended,
    this.distanceFrom,
    this.maxWalkMinutes,
    this.moveIn,
  });

  static const FilterState defaults = FilterState();

  /// Rent slider bounds. A `maxRent` at [rentSliderMax] means "10,000+", i.e. no cap.
  static const int rentSliderMin = 1500;
  static const int rentSliderMax = 10000;

  /// Distance slider bound. A `maxDistance` at this value means no distance limit.
  static const double distanceSliderMax = 10;

  /// The longest walking time that can be asked for.
  static const int walkMinutesMax = 120;

  final String university;
  final int minRent;
  final int maxRent;

  /// `null` means "Any".
  final PropertyType? type;
  final GenderPref gender;
  final FurnishedFilter furnished;
  final int minRooms;
  final double maxDistance;
  final List<String> amenities;

  /// Only listings that name a nearby service of this kind; `null` for any listing.
  final NearbyServiceType? near;
  final SortBy sortBy;

  /// The campus that [maxDistance], [maxWalkMinutes] and the nearest-first order are measured
  /// from, for listings of every university ([university] is the campus a listing is listed for).
  /// `null`: each listing's distance from its own campus.
  final String? distanceFrom;

  /// Only listings about this many minutes' walk away; `null` for no limit (see `walkingMinutes`).
  final int? maxWalkMinutes;

  /// Only listings a student moving in on this day (`yyyy-mm-dd`) can have a bed in (see
  /// `Property.isAvailableOn`); `null` for any day.
  final String? moveIn;

  /// The one campus every distance of this search is measured from; `null` when each listing is
  /// measured from its own and several universities are shown.
  String? get measureCampus => distanceFrom ?? (university == Catalog.allUniversities ? null : university);

  /// The furthest a listing may be, in km in a straight line, or `null` for no limit.
  double? get distanceLimitKm {
    final km = maxDistance < distanceSliderMax ? maxDistance : null;
    final minutes = maxWalkMinutes;
    if (minutes == null) return km;
    // Half a minute more: walking times are rounded to the nearest minute.
    final walk = kmWithinWalk(minutes + 0.5);
    return km == null ? walk : math.min(km, walk);
  }

  /// These filters as they are searched with. A nearest-first order over every university compares
  /// like with like only from one campus, so [campus] (the student's own) is filled in then.
  FilterState measuredFrom(String? campus) =>
      sortBy == SortBy.distance && measureCampus == null && Catalog.selectableUniversities.contains(campus)
          ? copyWith(distanceFrom: campus)
          : this;

  /// For keeping a student's filters on their device.
  Map<String, Object?> toMap() => {
        'university': university,
        'minRent': minRent,
        'maxRent': maxRent,
        'type': type?.label,
        'gender': gender.label,
        'furnished': furnished.label,
        'minRooms': minRooms,
        'maxDistance': maxDistance,
        'amenities': amenities,
        'near': near?.value,
        'sortBy': sortBy.value,
        'distanceFrom': distanceFrom,
        'maxWalkMinutes': maxWalkMinutes,
        'moveIn': moveIn,
      };

  /// Reads [toMap]. A value that is missing or no longer offered reads as the default, and a number
  /// outside what the filter controls can show is brought back inside.
  factory FilterState.fromMap(Map<String, dynamic> m) {
    int whole(String key, int fallback, int low, int high) {
      final v = m[key];
      return v is int ? v.clamp(low, high).toInt() : fallback;
    }

    final university = m['university'];
    final distance = m['maxDistance'];
    final saved = m['amenities'];
    final maxRent = whole('maxRent', rentSliderMax, rentSliderMin, rentSliderMax);
    final from = m['distanceFrom'];
    final walk = m['maxWalkMinutes'];
    final day = m['moveIn'];
    return FilterState(
      moveIn: day is String && Property.isCalendarDay(day) ? day : null,
      distanceFrom: from is String && Catalog.selectableUniversities.contains(from) ? from : null,
      maxWalkMinutes: walk is int ? walk.clamp(1, walkMinutesMax).toInt() : null,
      university: university is String && Catalog.universities.contains(university)
          ? university
          : Catalog.allUniversities,
      minRent: whole('minRent', 0, 0, maxRent),
      maxRent: maxRent,
      type: PropertyType.values.where((t) => t.label == m['type']).firstOrNull,
      gender: GenderPref.values.where((g) => g.label == m['gender']).firstOrNull ?? GenderPref.any,
      furnished:
          FurnishedFilter.values.where((f) => f.label == m['furnished']).firstOrNull ?? FurnishedFilter.any,
      minRooms: whole('minRooms', 1, 1, 4),
      maxDistance:
          distance is num ? distance.toDouble().clamp(0.5, distanceSliderMax).toDouble() : distanceSliderMax,
      amenities: [
        if (saved is List)
          for (final id in saved.whereType<String>())
            if (Catalog.amenities.any((a) => a.id == id)) id,
      ],
      near: NearbyServiceType.values.where((n) => n.value == m['near']).firstOrNull,
      sortBy: SortBy.values.where((s) => s.value == m['sortBy']).firstOrNull ?? SortBy.recommended,
    );
  }

  FilterState copyWith({
    String? university,
    int? minRent,
    int? maxRent,
    PropertyType? type,
    bool clearType = false,
    GenderPref? gender,
    FurnishedFilter? furnished,
    int? minRooms,
    double? maxDistance,
    List<String>? amenities,
    NearbyServiceType? near,
    bool clearNear = false,
    SortBy? sortBy,
    String? distanceFrom,
    bool clearDistanceFrom = false,
    int? maxWalkMinutes,
    bool clearMaxWalk = false,
    String? moveIn,
    bool clearMoveIn = false,
  }) =>
      FilterState(
        university: university ?? this.university,
        minRent: minRent ?? this.minRent,
        maxRent: maxRent ?? this.maxRent,
        type: clearType ? null : (type ?? this.type),
        gender: gender ?? this.gender,
        furnished: furnished ?? this.furnished,
        minRooms: minRooms ?? this.minRooms,
        maxDistance: maxDistance ?? this.maxDistance,
        amenities: amenities ?? this.amenities,
        near: clearNear ? null : (near ?? this.near),
        sortBy: sortBy ?? this.sortBy,
        distanceFrom: clearDistanceFrom ? null : (distanceFrom ?? this.distanceFrom),
        maxWalkMinutes: clearMaxWalk ? null : (maxWalkMinutes ?? this.maxWalkMinutes),
        moveIn: clearMoveIn ? null : (moveIn ?? this.moveIn),
      );
}
