import '../catalog.dart';
import '../enums.dart';
import '../logic/geo.dart';
import '../logic/text_tokens.dart';
import 'inspection.dart';
import 'json_utils.dart';

class NearbyService {
  const NearbyService({required this.name, required this.type, required this.distance});

  /// How many a listing may have, and the longest name and distance the listing form takes.
  static const int maxPerListing = 3;
  static const int maxNameLength = 80;
  static const int maxDistanceLength = 20;

  /// Whether the rules accept it: they limit the three texts together.
  bool get fitsRules => name.length + type.value.length + distance.length <= 200;

  final String name;
  final NearbyServiceType type;
  final String distance;

  Map<String, dynamic> toMap() => {'name': name, 'type': type.value, 'distance': distance};

  factory NearbyService.fromMap(Map<String, dynamic> m) => NearbyService(
        name: readString(m['name']),
        type: NearbyServiceType.fromValue(readStringOrNull(m['type'])),
        distance: readString(m['distance']),
      );
}

class Property {
  const Property({
    required this.id,
    required this.title,
    required this.address,
    required this.area,
    required this.university,
    required this.distanceKm,
    required this.monthlyRent,
    required this.deposit,
    required this.additionalCosts,
    required this.type,
    required this.gender,
    required this.furnished,
    required this.rooms,
    required this.availableBeds,
    required this.availability,
    this.availableFrom,
    this.pausedByOwner = false,
    required this.featured,
    required this.rating,
    required this.reviewCount,
    required this.views,
    required this.favoritesCount,
    required this.description,
    required this.rules,
    required this.amenities,
    required this.photos,
    this.videoUrl,
    this.lat,
    this.lng,
    required this.landlordId,
    required this.landlordName,
    required this.landlordPhone,
    this.landlordAvatarUrl,
    required this.nearbyServices,
    required this.createdAt,
    this.inspection,
    this.hidden = false,
    this.landlordVerified = false,
    this.requestsCount = 0,
    this.paused = false,
    this.featuredUntil = 0,
  });

  final String id;
  final String title;
  final String address;
  final String area;
  final String university;
  final double distanceKm;
  final int monthlyRent;
  final int deposit;
  final String additionalCosts;
  final PropertyType type;
  final GenderPref gender;
  final bool furnished;
  final int rooms;
  final int availableBeds;
  final AvailabilityStatus availability;

  /// The first day (`yyyy-mm-dd`) a free bed can be taken, or `null` when the listing does not say.
  /// A landlord sets it so students can search by move-in date: a listing full today may be free
  /// from next semester.
  final String? availableFrom;

  /// The landlord paused it: students are not shown it and send no new request, while the requests
  /// already made go on. Written by the landlord, unlike [hidden] and [paused] (a pause for being over
  /// the plan), which the server keeps; resuming here never undoes the server's pause.
  final bool pausedByOwner;

  /// Whether students are kept from this listing: by the owner's pause, or by the server ([hidden],
  /// which a pause for being over the plan also sets when read).
  bool get hiddenFromStudents => hidden || pausedByOwner;

  /// Whether a student moving in on [moveIn] (`yyyy-mm-dd`) can have a bed here. A listing that
  /// names a day is open from that day on; one that does not is open unless it is fully booked.
  bool isAvailableOn(String moveIn) {
    final from = availableFrom;
    if (from != null) return from.compareTo(moveIn) <= 0;
    return availability != AvailabilityStatus.fullyBooked;
  }

  /// Whether [value] is a real calendar day written `yyyy-mm-dd`.
  static bool isCalendarDay(String value) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
    if (m == null) return false;
    final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
    final date = DateTime.utc(y, mo, d);
    return date.year == y && date.month == mo && date.day == d;
  }
  final bool featured;
  final double rating;
  final int reviewCount;
  final int views;
  final int favoritesCount;
  final String description;
  final List<String> rules;
  final List<String> amenities;
  final List<String> photos;
  final String? videoUrl;

  /// Map position in degrees. Both or neither is set; legacy listings may have neither.
  final double? lat;
  final double? lng;
  final String landlordId;
  final String landlordName;

  /// The owner's phone number, which is kept off the listing document: [toMap] writes ''. A save
  /// stores this value privately (see `PropertyRepository.save`), and it is read back with
  /// `PropertyRepository.contactPhone`. Only a listing saved before then still carries it.
  final String landlordPhone;
  final String? landlordAvatarUrl;
  final List<NearbyService> nearbyServices;
  final int createdAt;

  /// An administrator's inspection mark, or null. Read only here: [toMap] leaves it out, and the
  /// rules refuse it from an owner (see `AdminRepository.setInspection`).
  final Inspection? inspection;

  /// Hidden from students: the landlord is suspended or their approval was withdrawn. Read only:
  /// the server keeps it (`functions/lib/visibility.js`), [toMap] leaves it out, and the rules let
  /// no client write it.
  final bool hidden;

  /// The "Verified landlord" badge: an administrator's approval of the landlord holds. Read only,
  /// kept by the server like [hidden].
  final bool landlordVerified;

  /// How many students have asked for a visit or to move in, which recommendations weigh against
  /// [views]. Read only, like [hidden]: the server counts it (`functions/lib/daily.js`).
  final int requestsCount;

  /// Paused because the landlord has more listings than their plan allows. A paused listing is also
  /// [hidden] (students do not see it), but nothing is deleted: renewing the plan shows it again. Read
  /// only: the server sets it (`functions/lib/billing-calls.js`).
  final bool paused;

  /// When a paid boost ends, in milliseconds (0: not boosted by a purchase). Read only, like [paused].
  final int featuredUntil;

  /// Whether [other] names the same title and place, which is what an inspection vouches for. The
  /// server removes the mark when these change (`functions/lib/listing.js`).
  bool isSamePlaceAs(Property other) =>
      title == other.title &&
      address == other.address &&
      university == other.university &&
      lat == other.lat &&
      lng == other.lng;

  String? get coverPhoto => photos.isEmpty ? null : photos.first;

  /// A listing's reviews go with it, so its owner may delete it only while it has none (the rules
  /// refuse otherwise; administrators always may).
  bool get ownerMayDelete => reviewCount == 0;

  /// Search keywords of the title, area, address, university and type label (see [keywordsFor]).
  /// Written on every save.
  List<String> get keywords => keywordsFor(
        title: title,
        area: area,
        address: address,
        university: university,
        typeLabel: type.label,
      );

  static const int _maxKeywords = 200;
  static const int _maxPrefixLength = 10;

  /// Each word folded and without the Arabic article (see `wordsOf`), and also as typed where that
  /// differs, which is what apps that search without folding ask for. Whole words come first, then
  /// their prefixes of length 2..10, so the cut at 200 unique entries drops prefixes before words.
  /// `keywordsFor` in `functions/lib/text.js` builds the same list.
  static List<String> keywordsFor({
    required String title,
    required String area,
    required String address,
    required String university,
    required String typeLabel,
  }) {
    final words = [
      for (final text in [title, area, address, university, typeLabel]) ...wordsOf(text),
    ];
    final whole = [
      for (final w in words) w.stem,
      for (final w in words)
        if (w.raw != w.stem) w.raw,
    ];
    final out = <String>{...whole};
    for (final word in whole) {
      final runes = word.runes.toList();
      for (var k = 2; k <= runes.length && k <= _maxPrefixLength; k++) {
        out.add(String.fromCharCodes(runes.take(k)));
      }
    }
    return out.take(_maxKeywords).toList();
  }

  /// Distance from [university]'s campus to the listing, in km with one decimal.
  /// `null` when the listing has no position or the university is unknown.
  static double? distanceFor(String university, double? lat, double? lng) {
    final campus = Catalog.locationOf(university);
    if (campus == null || lat == null || lng == null) return null;
    final km = haversineKm(campus.lat, campus.lng, lat, lng);
    return (km * 10).round() / 10;
  }

  /// Distance from [campus] to the listing in km, whichever campus it is listed for: the stored
  /// [distanceKm] for its own campus, otherwise measured from the pin. `null` when it cannot be
  /// known (another campus and no pin, or an unknown campus).
  double? distanceTo(String campus) => campus == university ? distanceKm : distanceFor(campus, lat, lng);

  /// Fields only the server (or an admin) may change. Clients never write them.
  static const serverManagedKeys = {
    'landlordId',
    'rating',
    'reviewCount',
    'views',
    'favoritesCount',
    'featured',
    'createdAt',
    'inspection',
    'hidden',
    'landlordVerified',
    'requestsCount',
    'paused',
    'pausedReason',
    'featuredUntil',
  };

  /// [toMap] without [serverManagedKeys], for landlord edits of an existing listing. With
  /// [keepBeds] the free beds and availability are left out too, so the stored ones stay.
  Map<String, dynamic> toEditableMap({bool keepBeds = false}) => toMap()
    ..removeWhere((k, _) => serverManagedKeys.contains(k))
    ..removeWhere((k, _) => keepBeds && (k == 'availableBeds' || k == 'availability'))
    // Without a pin no distance is computed, so an edit keeps the stored one instead of writing a default
    // (the rules check distanceKm against the pin whenever it changes).
    ..removeWhere((k, _) => k == 'distanceKm' && (lat == null || lng == null));

  /// Availability after a landlord edits the bed count.
  static AvailabilityStatus availabilityAfterEdit({required int beds, int? previousBeds,
      AvailabilityStatus current = AvailabilityStatus.available}) {
    if (beds <= 0) return AvailabilityStatus.fullyBooked;
    if (previousBeds != null && previousBeds <= 0 && current == AvailabilityStatus.fullyBooked) {
      return AvailabilityStatus.available;
    }
    return current;
  }

  Property copyWith({
    AvailabilityStatus? availability,
    double? rating,
    int? reviewCount,
    int? views,
    int? favoritesCount,
    Inspection? Function()? inspection,
    bool? hidden,
    bool? landlordVerified,
    bool? pausedByOwner,
  }) =>
      Property(
        id: id,
        title: title,
        address: address,
        area: area,
        university: university,
        distanceKm: distanceKm,
        monthlyRent: monthlyRent,
        deposit: deposit,
        additionalCosts: additionalCosts,
        type: type,
        gender: gender,
        furnished: furnished,
        rooms: rooms,
        availableBeds: availableBeds,
        availability: availability ?? this.availability,
        availableFrom: availableFrom,
        pausedByOwner: pausedByOwner ?? this.pausedByOwner,
        featured: featured,
        rating: rating ?? this.rating,
        reviewCount: reviewCount ?? this.reviewCount,
        views: views ?? this.views,
        favoritesCount: favoritesCount ?? this.favoritesCount,
        description: description,
        rules: rules,
        amenities: amenities,
        photos: photos,
        videoUrl: videoUrl,
        lat: lat,
        lng: lng,
        landlordId: landlordId,
        landlordName: landlordName,
        landlordPhone: landlordPhone,
        landlordAvatarUrl: landlordAvatarUrl,
        nearbyServices: nearbyServices,
        createdAt: createdAt,
        inspection: inspection == null ? this.inspection : inspection(),
        hidden: hidden ?? this.hidden,
        landlordVerified: landlordVerified ?? this.landlordVerified,
        requestsCount: requestsCount,
        paused: paused,
        featuredUntil: featuredUntil,
      );

  Map<String, dynamic> toMap() => {
        'title': title,
        'address': address,
        'area': area,
        'university': university,
        'distanceKm': distanceKm,
        'monthlyRent': monthlyRent,
        'deposit': deposit,
        'additionalCosts': additionalCosts,
        'type': type.label,
        'gender': gender.label,
        'furnished': furnished,
        'rooms': rooms,
        'availableBeds': availableBeds,
        'availability': availability.label,
        'availableFrom': availableFrom,
        'pausedByOwner': pausedByOwner,
        'featured': featured,
        'rating': rating,
        'reviewCount': reviewCount,
        'views': views,
        'favoritesCount': favoritesCount,
        'description': description,
        'rules': rules,
        'amenities': amenities,
        'photos': photos,
        'videoUrl': videoUrl,
        if (lat != null) 'lat': lat,
        if (lng != null) 'lng': lng,
        'keywords': keywords,
        'landlordId': landlordId,
        'landlordName': landlordName,
        // Every signed-in user reads listings (the rules refuse a number here).
        'landlordPhone': '',
        'landlordAvatarUrl': landlordAvatarUrl,
        'nearbyServices': nearbyServices.map((s) => s.toMap()).toList(),
        'createdAt': createdAt,
      };

  static String? _readDay(Object? v) => v is String && isCalendarDay(v) ? v : null;

  factory Property.fromMap(String id, Map<String, dynamic> m) => Property(
        id: id,
        title: readString(m['title']),
        address: readString(m['address']),
        area: readString(m['area']),
        university: readString(m['university']),
        distanceKm: readDouble(m['distanceKm'], 1),
        monthlyRent: readInt(m['monthlyRent']),
        deposit: readInt(m['deposit']),
        additionalCosts: readString(m['additionalCosts']),
        type: PropertyType.fromLabel(readStringOrNull(m['type'])),
        gender: GenderPref.fromLabel(readStringOrNull(m['gender'])),
        furnished: readBool(m['furnished']),
        rooms: readInt(m['rooms'], 1),
        availableBeds: readInt(m['availableBeds']),
        availability: AvailabilityStatus.fromLabel(readStringOrNull(m['availability'])),
        availableFrom: _readDay(m['availableFrom']),
        pausedByOwner: readBool(m['pausedByOwner']),
        featured: readBool(m['featured']),
        rating: readDouble(m['rating']),
        reviewCount: readInt(m['reviewCount']),
        views: readInt(m['views']),
        favoritesCount: readInt(m['favoritesCount']),
        description: readString(m['description']),
        rules: readStringList(m['rules']),
        amenities: readStringList(m['amenities']),
        photos: readStringList(m['photos']),
        videoUrl: readStringOrNull(m['videoUrl']),
        lat: readDoubleOrNull(m['lat']),
        lng: readDoubleOrNull(m['lng']),
        landlordId: readString(m['landlordId']),
        landlordName: readString(m['landlordName']),
        landlordPhone: readString(m['landlordPhone']),
        landlordAvatarUrl: readStringOrNull(m['landlordAvatarUrl']),
        nearbyServices: (m['nearbyServices'] is List)
            ? (m['nearbyServices'] as List)
                .whereType<Map>()
                .map((e) => NearbyService.fromMap(Map<String, dynamic>.from(e)))
                .toList()
            : const [],
        createdAt: readMillis(m['createdAt']),
        inspection: Inspection.fromValue(m['inspection']),
        hidden: readBool(m['hidden']) || readBool(m['paused']),
        landlordVerified: readBool(m['landlordVerified']),
        requestsCount: readInt(m['requestsCount']),
        paused: readBool(m['paused']),
        featuredUntil: readInt(m['featuredUntil']),
      );
}
