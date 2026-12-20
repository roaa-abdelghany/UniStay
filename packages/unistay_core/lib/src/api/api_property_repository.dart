import 'dart:async';

import 'package:unistay_domain/unistay_domain.dart';

import 'api_client.dart';

/// Listings served by the UniStay API (`/v1/listings`), for the builds that turn the `listings` area on (see [ApiConfig]).
///
/// What the API does not do yet is handed to [fallback] (the Firestore repository), and listed here so nothing is silently
/// half-moved: map ring searches (`planAround`), `nearest`, `candidates`, `comparable`, `dailyStats`, `moderationPage`,
/// `setFeatured`, `updateLandlordContact`, `uploadPhoto` and `seedSampleListings`. While those still read Firestore,
/// use this on a staging copy, not for real users.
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
  static Map<String, String>? queryFor(FilterState f, String text, {int offset = 0, int limit = 20}) {
    if (planAround(f) != null) return null;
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
    return q;
  }

  @override
  Future<PropertyPage> search(FilterState filters, String text, {Object? cursor, int limit = 20}) async {
    final offset = cursor is int ? cursor : 0;
    final q = queryFor(filters, text, offset: offset, limit: limit);
    if (q == null) return fallback.search(filters, text, cursor: cursor, limit: limit);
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

  /// A value now and again every [pollEvery] while someone listens; an error is passed on once and the stream goes on.
  Stream<T> _poll<T>(Future<T> Function() read) {
    late final StreamController<T> c;
    Timer? timer;
    var busy = false;
    Future<void> tick() async {
      if (busy || c.isClosed) return;
      busy = true;
      try {
        final v = await read();
        if (!c.isClosed) c.add(v);
      } on Object catch (e, s) {
        if (!c.isClosed) c.addError(e, s);
      } finally {
        busy = false;
      }
    }

    c = StreamController<T>(
      onListen: () {
        tick();
        timer = Timer.periodic(pollEvery, (_) => tick());
      },
      onCancel: () => timer?.cancel(),
    );
    return c.stream;
  }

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

  // ---- not in the API yet: Firestore still answers ----

  @override
  Future<List<DailyStats>> dailyStats(String propertyId, {required String landlordId, required String fromDay}) =>
      fallback.dailyStats(propertyId, landlordId: landlordId, fromDay: fromDay);

  @override
  Future<PropertyPage> moderationPage({Object? cursor, int limit = 20}) => fallback.moderationPage(cursor: cursor, limit: limit);

  @override
  Future<List<Property>> nearest({String? university, int limit = 10}) => fallback.nearest(university: university, limit: limit);

  @override
  Future<List<Property>> candidates(
          {required String university, required int budget, CandidateSlice slice = CandidateSlice.nearBudget}) =>
      fallback.candidates(university: university, budget: budget, slice: slice);

  @override
  Future<List<Property>> comparable(Property listing) => fallback.comparable(listing);

  @override
  Future<List<String>> updateLandlordContact(UserProfile landlord) => fallback.updateLandlordContact(landlord);

  @override
  Future<void> setFeatured(String propertyId, bool featured) => fallback.setFeatured(propertyId, featured);

  @override
  Future<String> uploadPhoto({required String landlordId, required List<int> bytes, required String fileName}) =>
      fallback.uploadPhoto(landlordId: landlordId, bytes: bytes, fileName: fileName);

  @override
  Future<void> seedSampleListings(UserProfile owner) => fallback.seedSampleListings(owner);
}
