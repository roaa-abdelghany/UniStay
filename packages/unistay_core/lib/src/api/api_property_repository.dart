import 'package:unistay_domain/unistay_domain.dart';

import 'api_client.dart';
import 'api_poll.dart';

/// Listings served by the UniStay API (`/v1/listings`), for the builds that turn the `listings` area on (see [ApiConfig]).
///
/// Photos are still stored in Firebase Storage (by design), and the sample listings for development are written to
/// Firestore: those two go to [fallback] (the Firestore repository).
class ApiPropertyRepository implements PropertyRepository {
  ApiPropertyRepository(this._api, this.fallback, {this.pollEvery = const Duration(seconds: 20)});

  final ApiClient _api;
  final PropertyRepository fallback;

  /// How often the "live" streams look again (the API has no push yet).
  final Duration pollEvery;

  // ---- reading ----

  Property _parse(Object? json) {
    final m = Map<String, dynamic>.from(json as Map);
    return Property.fromMap('${m['id']}', m);
  }

  List<Property> _items(Object? json) => ((json as Map)['items'] as List).map(_parse).toList();

  /// The query the API understands. Null when the filters need what only Firestore does (a search around a campus).
  static Map<String, String> queryFor(FilterState f, String text, {int offset = 0, int limit = 20}) {
    final around = planAround(f);
    final q = <String, String>{'limit': '$limit', 'offset': '$offset', 'sort': f.sortBy.value};
    if (text.trim().isNotEmpty) q['q'] = text.trim();
    if (f.university != Catalog.allUniversities) q['university'] = f.university;
    if (f.minRent > 0) q['minRent'] = '${f.minRent}';
    if (f.maxRent < FilterState.rentSliderMax) q['maxRent'] = '${f.maxRent}';
    if (f.type != null) q['type'] = f.type!.label;
    if (f.gender != GenderPref.any) q['gender'] = f.gender.label;
    if (f.furnished == FurnishedFilter.furnished) q['furnished'] = 'true';
    if (f.furnished == FurnishedFilter.unfurnished) q['furnished'] = 'false';
    if (f.minRooms > 1) q['minRooms'] = '${f.minRooms}';
    if (f.maxDistance < FilterState.distanceSliderMax) q['maxDistance'] = '${f.maxDistance}';
    if (f.amenities.isNotEmpty) q['amenities'] = f.amenities.join(',');
    if (f.moveIn != null) q['moveIn'] = f.moveIn!;
    if (around != null) {
      // Measured from the campus, not by the distance each listing stores for its own university.
      q.remove('maxDistance');
      q.addAll(_point(Catalog.locationOf(around.campus)!));
      if (around.maxKm != null) q['maxKm'] = '${around.maxKm}';
    }
    return q;
  }

  @override
  Future<PropertyPage> search(FilterState filters, String text, {Object? cursor, int limit = 20}) async {
    final offset = cursor is int ? cursor : 0;
    final q = queryFor(filters, text, offset: offset, limit: limit);
    try {
      final json = await _api.get('/v1/listings', query: q) as Map;
      final items = _items(json);
      final next = offset + items.length;
      final hasMore = next < (json['total'] as int);
      return PropertyPage(items: items, hasMore: hasMore, cursor: hasMore ? next : null);
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  @override
  Future<Property?> getById(String id) async {
    try {
      return _parse(await _api.get('/v1/listings/${Uri.encodeComponent(id)}'));
    } on ApiException catch (e) {
      if (e.notFound) return null;
      throw e.toFailure();
    }
  }

  @override
  Stream<Property?> watchById(String id) => _poll(() => getById(id));

  @override
  Future<List<Property>> byIds(List<String> ids) async {
    final found = await Future.wait(ids.map(getById));
    return [for (final p in found) if (p != null) p];
  }

  @override
  Future<List<Property>> featured({int limit = 10}) async {
    try {
      return _items(await _api.get('/v1/listings', query: {'featured': 'true', 'sort': 'newest', 'limit': '$limit'}));
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  Future<List<Property>> _mine() async {
    try {
      return ((await _api.get('/v1/my/listings')) as List).map(_parse).toList();
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  @override
  Stream<List<Property>> watchByLandlord(String landlordId) => _poll(_mine);

  @override
  Future<List<Property>> allByLandlord(String landlordId) => _mine();

  Stream<T> _poll<T>(Future<T> Function() read) => pollStream(read, pollEvery);

  // ---- writing ----

  /// What the owner may write (the API drops the rest anyway): no counters, no flags that belong to the server.
  Map<String, dynamic> _ownerBody(Property p, {required bool keepBeds}) {
    final m = p.toMap();
    final body = <String, dynamic>{
      for (final k in const [
        'title', 'address', 'area', 'university', 'distanceKm', 'monthlyRent', 'deposit', 'additionalCosts', 'type',
        'gender', 'furnished', 'rooms', 'description', 'rules', 'amenities', 'photos', 'nearbyServices', 'lat', 'lng',
        'pausedByOwner',
      ])
        if (m.containsKey(k)) k: m[k],
      'landlordPhone': p.landlordPhone,
      // Sent even when null, so an edit can clear the day.
      'availableFrom': p.availableFrom,
    };
    if (!keepBeds) {
      body['availableBeds'] = m['availableBeds'];
      body['availability'] = m['availability'];
    }
    return body;
  }

  @override
  Future<String> save(Property property, {bool keepBeds = false}) async {
    try {
      if (property.id.isEmpty) {
        final r = await _api.post('/v1/listings', _ownerBody(property, keepBeds: false)) as Map;
        return '${r['id']}';
      }
      await _api.patch('/v1/listings/${Uri.encodeComponent(property.id)}', _ownerBody(property, keepBeds: keepBeds));
      return property.id;
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  @override
  Future<void> delete(Property property) async {
    try {
      await _api.delete('/v1/listings/${Uri.encodeComponent(property.id)}');
    } on ApiException catch (e) {
      if (!e.notFound) throw e.toFailure();
    }
  }

  @override
  Future<void> setAvailability(String propertyId, AvailabilityStatus status,
      {int? availableBeds, String? Function()? availableFrom}) async {
    try {
      await _api.patch('/v1/listings/${Uri.encodeComponent(propertyId)}', {
        'availability': status.label,
        if (availableBeds != null) 'availableBeds': availableBeds,
        if (availableFrom != null) 'availableFrom': availableFrom(),
      });
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  @override
  Future<void> setPaused(String propertyId, bool paused) async {
    try {
      // The owner's pause; the server's own `paused` (over the plan) cannot be written from here.
      await _api.patch('/v1/listings/${Uri.encodeComponent(propertyId)}', {'pausedByOwner': paused});
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  @override
  Future<void> incrementViews(String propertyId, String uid) async {
    try {
      await _api.post('/v1/listings/${Uri.encodeComponent(propertyId)}/view');
    } on ApiException {
      // A view that is not counted is not worth an error on the screen.
    }
  }

  // ---- the owner's phone number ----

  @override
  Future<String?> contactPhone(String propertyId) async {
    try {
      final r = await _api.get('/v1/listings/${Uri.encodeComponent(propertyId)}/contact') as Map;
      return (r['phone'] as String?) ?? '';
    } on ApiException catch (e) {
      if (e.status == 403 || e.notFound) return null;
      throw e.toFailure();
    }
  }

  @override
  Stream<String?> watchContactPhone(String propertyId, String studentId) => _poll(() => contactPhone(propertyId));

  @override
  Future<void> saveContactPhone(String propertyId, String phone) async {
    try {
      await _api.patch('/v1/listings/${Uri.encodeComponent(propertyId)}', {'landlordPhone': phone});
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  // ---- around a campus, recommendations, moderation, numbers ----

  Future<List<Property>> _listings(Map<String, String> query) async {
    try {
      return _items(await _api.get('/v1/listings', query: query));
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  static Map<String, String> _point(({double lat, double lng}) at) => {'lat': '${at.lat}', 'lng': '${at.lng}'};

  @override
  Future<List<Property>> nearest({String? university, int limit = 10}) {
    final at = university == null ? null : Catalog.locationOf(university);
    return _listings({
      'sort': 'distance',
      'limit': '$limit',
      if (at != null) ..._point(at) else if (university != null) 'university': university,
    });
  }

  @override
  Future<List<Property>> candidates(
      {required String university, required int budget, CandidateSlice slice = CandidateSlice.nearBudget}) {
    if (budget <= 0) {
      if (slice != CandidateSlice.nearBudget) return Future.value(const []);
      return _listings({'university': university, 'sort': 'newest', 'limit': '30'});
    }
    return _listings({
      if (slice != CandidateSlice.elsewhere) 'university': university,
      'maxRent': '$budget',
      'sort': slice == CandidateSlice.cheaper ? 'price_asc' : 'price_desc',
      'limit': slice == CandidateSlice.cheaper ? '20' : '30',
    });
  }

  @override
  Future<List<Property>> comparable(Property listing) async {
    Future<List<Property>> similar(String key, String value) =>
        _listings({'type': listing.type.label, key: value, 'limit': '50'});
    final area = listing.area.trim().isEmpty ? const <Property>[] : await similar('area', listing.area);
    // The area is enough for a guide: the university is not asked.
    final inArea = PriceGuide.of(listing, area)?.scope == PriceScope.area;
    final university = inArea ? const <Property>[] : await similar('university', listing.university);
    final seen = <String>{listing.id};
    return [
      for (final p in [...area, ...university])
        if (seen.add(p.id)) p,
    ];
  }

  @override
  Future<PropertyPage> moderationPage({Object? cursor, int limit = 20}) async {
    final offset = cursor is int ? cursor : 0;
    try {
      final json = await _api.get('/v1/admin/listings', query: {'offset': '$offset', 'limit': '$limit'}) as Map;
      final items = _items(json);
      final next = offset + items.length;
      final hasMore = next < (json['total'] as int);
      return PropertyPage(items: items, hasMore: hasMore, cursor: hasMore ? next : null);
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  @override
  Future<List<DailyStats>> dailyStats(String propertyId, {required String landlordId, required String fromDay}) async {
    try {
      final list = (await _api.get('/v1/listings/${Uri.encodeComponent(propertyId)}/stats', query: {'from': fromDay})) as List;
      return [for (final raw in list) DailyStats.fromMap('${(raw as Map)['day']}', Map<String, dynamic>.from(raw))];
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  @override
  Future<void> setFeatured(String propertyId, bool featured) async {
    try {
      await _api.post('/v1/admin/listings/${Uri.encodeComponent(propertyId)}/featured', {'featured': featured});
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  /// The name and picture follow the account record ([ApiAccount]); the number is stored per listing.
  @override
  Future<List<String>> updateLandlordContact(UserProfile landlord) async {
    final failed = <String>[];
    for (final p in await _mine()) {
      try {
        await saveContactPhone(p.id, landlord.phone);
      } on AppFailure {
        failed.add(p.title);
      }
    }
    return failed;
  }

  // ---- kept in Firebase ----

  @override
  Future<String> uploadPhoto({required String landlordId, required List<int> bytes, required String fileName}) =>
      fallback.uploadPhoto(landlordId: landlordId, bytes: bytes, fileName: fileName);

  @override
  Future<void> seedSampleListings(UserProfile owner) => fallback.seedSampleListings(owner);
}
