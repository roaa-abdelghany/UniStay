import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../seed/sample_data.dart';
import 'collections.dart';
import 'photo_paths.dart';
import 'reviewer_key.dart';

/// Server paging for listing search, kept apart from Firestore so it can be tested.
///
/// Reads pages of [limit] raw documents through [fetch] (given the last raw document read),
/// keeps what [parse] and [filter] accept, and stops once [limit] listings matched, the server
/// has no more, or [maxTrips] round trips were used. The cursor is always the last raw document
/// read, so a page without matches still moves forward.
Future<PropertyPage> pageSearch<D>({
  required Future<List<D>> Function(D? after, int limit) fetch,
  required Property? Function(D doc) parse,
  required List<Property> Function(List<Property> parsed) filter,
  required D? cursor,
  required int limit,
  int maxTrips = 5,
}) async {
  final matches = <Property>[];
  D? last = cursor;
  var hasMore = true;
  for (var trip = 0;
      trip < maxTrips && hasMore && matches.length < limit;
      trip++) {
    final docs = await fetch(last, limit);
    if (docs.isEmpty) {
      hasMore = false;
      break;
    }
    last = docs.last;
    hasMore = docs.length >= limit;
    final parsed = <Property>[];
    for (final doc in docs) {
      final p = parse(doc);
      if (p != null) parsed.add(p);
    }
    matches.addAll(filter(parsed));
  }
  return PropertyPage(items: matches, cursor: last, hasMore: hasMore);
}

/// Chooses the `limit` nearest listings with at most [perLandlord] from any one landlord, so that
/// one account cannot fill the list. Reads pages through [fetch] (in distance order, given the
/// last document read) until the list is full, and no further than [landlordCap] + [limit]
/// documents: enough that one landlord's listings cannot be all there is. Places still empty then
/// go to the nearest of those passed over. The result is in distance order.
Future<List<Property>> pickNearest<D>({
  required Future<List<D>> Function(D? after, int limit) fetch,
  required Property? Function(D doc) parse,
  required int limit,
  int perLandlord = 2,
  int landlordCap = 50,
}) async {
  final maxRead = landlordCap + limit;
  final seen = <Property>[];
  final chosen = <Property>{};
  final perOwner = <String, int>{};
  D? after;
  var read = 0;
  while (chosen.length < limit && read < maxRead) {
    final size = (limit * 2).clamp(1, maxRead - read);
    final docs = await fetch(after, size);
    for (final doc in docs) {
      final p = parse(doc);
      // A hidden listing takes no place in the list: students are not shown it.
      if (p == null || p.hiddenFromStudents) continue;
      seen.add(p);
      final owned = perOwner[p.landlordId] ?? 0;
      if (chosen.length < limit && owned < perLandlord) {
        chosen.add(p);
        perOwner[p.landlordId] = owned + 1;
      }
    }
    read += docs.length;
    if (docs.length < size) break;
    after = docs.last;
  }
  for (final p in seen) {
    if (chosen.length >= limit) break;
    chosen.add(p);
  }
  return [
    for (final p in seen)
      if (chosen.contains(p)) p,
  ];
}

/// How far, in km, the circles reach that a nearest-first search around a campus reads one after
/// the other; past the last, everything else is read.
const aroundRingsKm = [3.0, 10.0, 30.0];

/// The most documents one query of a search around a campus reads before the search looks at what
/// it has; it reads on from there when that is not enough.
const aroundReadCap = 500;

/// How many documents a query of a nearest-first search without a distance limit reads at first.
/// The next read asks for as many, and each one after it for twice as many as the one before, up to
/// [aroundReadCap], so that a crowded surrounding does not take many round trips.
const nearestPageSize = 40;

/// One query of a search around a campus: the listings whose [field] lies between [from] and [to]
/// (open-ended where null; [fromOpen] and [toOpen] leave that end out), listed for [university] when
/// given. Its order starts with the values nearest the campus, so that a read cut short has left out
/// only listings farther away than those it gave.
class AroundQuery {
  const AroundQuery(
    this.field, {
    this.university,
    this.from,
    this.to,
    this.fromOpen = false,
    this.toOpen = false,
    this.descending = false,
  });

  /// `lat` or `distanceKm`.
  final String field;
  final String? university;
  final double? from;
  final double? to;
  final bool fromOpen;
  final bool toOpen;
  final bool descending;
}

/// The queries for the listings that may be between [inner] and [outer] km of [campus] (no end when
/// [outer] is null): those whose pin lies in that band of latitude, whatever their university, south
/// and north of the campus each read outwards from it, and those listed for the campus by their
/// stored distance, which finds the ones without a pin. A listing of another campus without a pin
/// cannot be measured, so it is not found.
List<AroundQuery> aroundQueries(String campus, double inner, double? outer) {
  final at = Catalog.locationOf(campus)!;
  // A margin for distances rounded to 0.1 km.
  double degrees(double km) => latitudeDegreesFor(km + 0.1);
  final near = inner > 0 ? degrees(inner) : null;
  final far = outer == null ? null : degrees(outer);
  return [
    AroundQuery('lat',
        from: far == null ? null : at.lat - far,
        to: near == null ? at.lat : at.lat - near,
        toOpen: near != null,
        descending: true),
    AroundQuery('lat',
        from: near == null ? at.lat : at.lat + near,
        fromOpen: true,
        to: far == null ? null : at.lat + far),
    AroundQuery('distanceKm',
        university: campus,
        from: inner > 0 ? inner : null,
        fromOpen: true,
        to: outer),
  ];
}

/// What one read of a circle gave. [next] reads on, and is null once the whole circle has been read;
/// until then only up to [reachKm] from the campus is every listing known to be among those read.
typedef AroundRead = ({List<Property> found, double reachKm, Object? next});

/// Where one query of a circle stands: the last document read, how far that reaches and how often
/// the query has been read.
typedef _Place<D> = ({D? after, bool done, double reachKm, int reads});

/// Reads each of [queries] from where [from] (the `next` of the read before) left it, [pageSize]
/// documents at a time and up to [cap] of each. [fetch] gives the documents of a query after one of
/// them, [parse] the listing of a document (null for a malformed one) and [value] a number of it.
///
/// With [nearestFirst] one call reads one page of a query, starting at [pageSize] and growing as
/// [nearestPageSize] describes, and only of the queries that reach least far: reading further where
/// another query already reaches farther makes no listing certain.
Future<AroundRead> readAround<D>({
  required String campus,
  required List<AroundQuery> queries,
  required Future<List<D>> Function(AroundQuery query, D? after, int limit)
      fetch,
  required Property? Function(D doc) parse,
  required num? Function(D doc, String field) value,
  required Object? from,
  int cap = aroundReadCap,
  int pageSize = 100,
  bool nearestFirst = false,
}) async {
  final at = Catalog.locationOf(campus)!;
  final places = from is List<_Place<D>>
      ? from
      : List<_Place<D>>.filled(
          queries.length, (after: null, done: false, reachKm: 0, reads: 0));
  final found = <Property>[];
  Future<_Place<D>> readOn(AroundQuery query, _Place<D> place) async {
    var (:after, :done, :reachKm, :reads) = place;
    var size = pageSize;
    if (nearestFirst) {
      for (var i = 1; i < reads && size < cap; i++) {
        size *= 2;
      }
      if (size > cap) size = cap;
    }
    final most = nearestFirst ? size : cap;
    for (var read = 0; !done && read < most;) {
      final docs = await fetch(query, after, size);
      for (final doc in docs) {
        final listing = parse(doc);
        if (listing != null) found.add(listing);
      }
      read += docs.length;
      done = docs.length < size;
      if (docs.isEmpty) break;
      after = docs.last;
      final last = value(docs.last, query.field);
      if (last != null) {
        // A degree of latitude is more than 111 km; the margin is for rounded distances.
        reachKm = query.field == 'lat'
            ? (last - at.lat).abs() * 111.0 - 0.1
            : last.toDouble();
      }
    }
    return (after: after, done: done, reachKm: reachKm, reads: reads + 1);
  }

  double shortestReach(List<_Place<D>> of) {
    var reach = double.infinity;
    for (final place in of) {
      if (!place.done && place.reachKm < reach) reach = place.reachKm;
    }
    return reach;
  }

  // Half a kilometre, or half as far again, still counts as reaching least far.
  final shortest = shortestReach(places);
  final lagging = shortest + (shortest > 0.5 ? shortest / 2 : 0.5);
  final next = await Future.wait([
    for (var i = 0; i < queries.length; i++)
      places[i].done || (nearestFirst && places[i].reachKm > lagging)
          ? Future.value(places[i])
          : readOn(queries[i], places[i]),
  ]);
  return (
    found: found,
    reachKm: shortestReach(next),
    next: next.every((p) => p.done) ? null : next
  );
}

/// Where a search around a campus stands between two pages.
class AroundCursor {
  const AroundCursor(
      {required this.ready,
      required this.farther,
      required this.seen,
      required this.rings,
      this.position});

  /// Matches in their final order that no page has returned yet.
  final List<Property> ready;

  /// Listings read that are farther than the circle reached so far.
  final List<Property> farther;

  /// The ids of every listing read.
  final Set<String> seen;

  /// How many circles have been read to their end.
  final int rings;

  /// Where the reading of the next circle stands, when it was cut short.
  final Object? position;
}

/// One page of the listings around [campus]. [read] gives listings that may lie farther than `inner`
/// km from it and no farther than `outer` (no end when null), going on from where its last read of
/// that circle stopped; it may give others, and the same one twice. [filter] keeps those that match,
/// in the order wanted.
///
/// With [maxKm] that circle is read whole and returned in [filter]'s order. Without it, [filter]
/// orders by distance: circles are read outwards until a page is full, and a listing is returned
/// only once everything nearer has been read, so pages follow each other nearest first.
///
/// A circle too large for one read is read on, up to [maxCutReads] times for one page (5 with
/// [maxKm]; 20 without, where the reads are far smaller). The page may then be short or empty, and
/// says there is more.
Future<PropertyPage> pageAround({
  required Future<AroundRead> Function(
          double inner, double? outer, Object? from)
      read,
  required List<Property> Function(List<Property> found) filter,
  required String campus,
  required double? maxKm,
  required AroundCursor? cursor,
  required int limit,
  int? maxCutReads,
}) async {
  final mostCutReads = maxCutReads ?? (maxKm == null ? 20 : 5);
  final List<double?> circles =
      maxKm == null ? [...aroundRingsKm, null] : [maxKm];
  final ready = [...?cursor?.ready];
  var farther = [...?cursor?.farther];
  final seen = {...?cursor?.seen};
  var rings = cursor?.rings ?? 0;
  var position = cursor?.position;
  var cutReads = 0;
  while (ready.length < limit &&
      rings < circles.length &&
      cutReads < mostCutReads) {
    final outer = circles[rings];
    final result =
        await read(rings == 0 ? 0 : circles[rings - 1]!, outer, position);
    position = result.next;
    final complete = position == null;
    final matches = filter([
      ...farther,
      for (final p in result.found)
        if (seen.add(p.id)) p,
    ]);
    bool reached(Property p) {
      // An order of its own holds only over the whole circle.
      if (maxKm != null) return complete;
      if (complete && outer == null) return true;
      final km = p.distanceTo(campus);
      if (km == null || (outer != null && km > outer)) return false;
      return complete || km <= result.reachKm;
    }

    ready.addAll(matches.where(reached));
    farther = [
      for (final p in matches)
        if (!reached(p)) p,
    ];
    if (complete) {
      rings++;
    } else {
      cutReads++;
    }
  }
  final rest = ready.skip(limit).toList();
  final more = rest.isNotEmpty || rings < circles.length;
  return PropertyPage(
    items: ready.take(limit).toList(),
    cursor: more
        ? AroundCursor(
            ready: rest,
            farther: farther,
            seen: seen,
            rings: rings,
            position: position)
        : null,
    hasMore: more,
  );
}

/// Reads a list to its end: [fetch] gives the page after a document (the first one after null),
/// and a page shorter than [pageSize] is the last. A page that fails fails the whole read, so the
/// result is never a part of the list.
Future<List<D>> readEveryPage<D>({
  required Future<List<D>> Function(D? after) fetch,
  required int pageSize,
}) async {
  final all = <D>[];
  D? after;
  while (true) {
    final page = await fetch(after);
    all.addAll(page);
    if (page.length < pageSize) return all;
    after = page.last;
  }
}

/// How many documents [_readAll] asks for at a time.
const _wholeListPageSize = 500;

/// Every document [query] matches, read from the server (never from the cache, which may hold only
/// some of them) in the order of their ids. Every one is parsed: leaving one out would make counts
/// over the result wrong. [query] filters by equality only, so no composite index is needed.
Future<List<T>> _readAll<T>(
  Query<Map<String, dynamic>> query,
  T Function(String id, Map<String, dynamic> data) parse,
) async {
  final ordered = query.orderBy(FieldPath.documentId).limit(_wholeListPageSize);
  final docs = await readEveryPage<QueryDocumentSnapshot<Map<String, dynamic>>>(
    pageSize: _wholeListPageSize,
    fetch: (after) async =>
        (await (after == null ? ordered : ordered.startAfterDocument(after))
                .get(const GetOptions(source: Source.server)))
            .docs,
  );
  return [for (final d in docs) parse(d.id, d.data())];
}

/// Parses every document of a query, leaving out any that fail to parse so one
/// malformed document cannot break the whole list.
List<T> _parseDocs<T>(
  QuerySnapshot<Map<String, dynamic>> s,
  T Function(String id, Map<String, dynamic> data) parse,
) {
  final out = <T>[];
  for (final d in s.docs) {
    try {
      out.add(parse(d.id, d.data()));
    } catch (_) {
      // Malformed document: skip it.
    }
  }
  return out;
}

const _imageContentTypes = {
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'webp': 'image/webp',
  'gif': 'image/gif',
};

/// How long a listing photo may be kept by browsers and caches on the way.
const photoCacheControl = 'public, max-age=31536000, immutable';

/// The content type of an image the apps upload, by the file name's extension; null for any other
/// file.
String? imageContentType(String fileName) {
  final dot = fileName.lastIndexOf('.');
  return dot < 0
      ? null
      : _imageContentTypes[fileName.substring(dot + 1).toLowerCase()];
}

// ---------------------------------------------------------------------------
// Users
// ---------------------------------------------------------------------------

class FirestoreUserRepository implements UserRepository {
  FirestoreUserRepository([FirebaseFirestore? db])
      : _db = db ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;

  @override
  Future<ReplyTime?> replyTime(String landlordId) async {
    if (landlordId.isEmpty) return null;
    final data = (await _db.replyTimes.doc(landlordId).get()).data();
    return data == null ? null : ReplyTime.fromMap(data);
  }

  @override
  Stream<UserProfile?> watchProfile(String uid) => _db.users
      .doc(uid)
      .snapshots()
      // "Missing" from an empty offline cache is not proof: only the server can say so.
      .where((s) => s.exists || !s.metadata.isFromCache)
      .map((s) => s.exists ? UserProfile.fromMap(s.id, s.data()!) : null);

  @override
  Future<void> saveProfile(UserProfile profile) =>
      _db.users.doc(profile.id).set(profile.toMap(), SetOptions(merge: true));

  @override
  Future<void> setFavorite(String uid, String propertyId, bool favorite) async {
    final userRef = _db.users.doc(uid);
    final propertyRef = _db.properties.doc(propertyId);
    // The caller's marker under the listing lets the rules check the counter step.
    final markerRef = propertyRef.collection(Col.favoritedBy).doc(uid);
    final favoritesChange = favorite
        ? FieldValue.arrayUnion([propertyId])
        : FieldValue.arrayRemove([propertyId]);
    final batch = _db.batch()..update(userRef, {'favorites': favoritesChange});
    if (favorite) {
      batch.set(markerRef, <String, dynamic>{});
    } else {
      batch.delete(markerRef);
    }
    batch.update(propertyRef,
        {'favoritesCount': FieldValue.increment(favorite ? 1 : -1)});
    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied' && e.code != 'not-found') rethrow;
      // The listing was deleted or its counter is out of sync: still save the user's own favorite.
      await userRef.update({'favorites': favoritesChange});
    }
  }

  @override
  Future<void> saveHistory(String uid,
          {List<String>? recentlyViewed, List<String>? recentSearches}) =>
      _db.users.doc(uid).update({
        if (recentlyViewed != null) 'recentlyViewed': recentlyViewed,
        if (recentSearches != null) 'recentSearches': recentSearches,
      });

  @override
  Future<void> saveLanguage(String uid, String code) =>
      _db.users.doc(uid).update({'language': code});

  @override
  Future<StudentCard?> studentCard(String studentId) async {
    try {
      final card = await _db.studentCards.doc(studentId).get();
      return card.exists ? StudentCard.fromMap(card.id, card.data()!) : null;
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') return null;
      rethrow;
    }
  }

  @override
  Stream<Suspension?> watchSuspension(String uid) =>
      _db.suspensions.doc(uid).snapshots().map((s) {
        final data = s.data();
        return data == null ? null : Suspension.fromMap(s.id, data);
      });

  @override
  Future<AccountRestriction?> restriction(String uid) async {
    const server = GetOptions(source: Source.server);
    // Both are readable by the account itself, and say nothing about anyone else.
    if ((await _db.suspensions.doc(uid).get(server)).exists)
      return AccountRestriction.suspended;
    final until =
        (await _db.rateLimits.doc(uid).get(server)).data()?['blockedUntil'];
    return until is Timestamp && until.toDate().isAfter(DateTime.now())
        ? AccountRestriction.rateLimited
        : null;
  }

  @override
  Future<void> repairFavorites(String uid, List<String> favorites) async {
    final userRef = _db.users.doc(uid);
    // The first failure, thrown once every listing has been tried.
    Object? failure;
    for (final propertyId in favorites) {
      try {
        // Read the saved list from the server before each id: one removed since the caller read it is skipped.
        final current =
            await userRef.get(const GetOptions(source: Source.server));
        final saved =
            (current.data()?['favorites'] as List?)?.whereType<String>() ??
                const <String>[];
        if (!saved.contains(propertyId)) continue;
        final marker = await _db.properties
            .doc(propertyId)
            .collection(Col.favoritedBy)
            .doc(uid)
            .get();
        if (marker.exists) continue;
        // Removing it does not touch the counter (no marker, so the batch is refused and only the
        // user's list changes); adding it again writes the marker and the counter step.
        await setFavorite(uid, propertyId, false);
        try {
          await setFavorite(uid, propertyId, true);
        } on FirebaseException catch (e) {
          if (e.code == 'permission-denied' || e.code == 'not-found') rethrow;
          // Not added again: put the id back so the user does not lose it.
          await userRef.update({
            'favorites': FieldValue.arrayUnion([propertyId])
          });
        }
      } catch (e) {
        // The others are still tried; the next verified start tries again.
        failure ??= e;
      }
    }
    if (failure != null) throw failure;
  }
}

// ---------------------------------------------------------------------------
// Properties
// ---------------------------------------------------------------------------

class FirestorePropertyRepository implements PropertyRepository {
  FirestorePropertyRepository({FirebaseFirestore? db, FirebaseStorage? storage})
      : _db = db ?? FirebaseFirestore.instance,
        _storage = storage ?? FirebaseStorage.instance;

  final FirebaseFirestore _db;
  final FirebaseStorage _storage;

  static const _maxPhotoBytes = 8 * 1024 * 1024;
  static const _emulatorStoragePrefix = 'http://localhost:9199/';

  List<Property> _map(QuerySnapshot<Map<String, dynamic>> s) =>
      _parseDocs(s, Property.fromMap)
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  @override
  Stream<List<Property>> watchByLandlord(String landlordId) => _db.properties
      .where('landlordId', isEqualTo: landlordId)
      .limit(100)
      .snapshots()
      .map(_map);

  @override
  Future<List<Property>> allByLandlord(String landlordId) => _readAll(
      _db.properties.where('landlordId', isEqualTo: landlordId),
      Property.fromMap);

  // The rules answer an owner only a query that names them. At most one document a day, so the
  // read is bounded by [fromDay]; ordering by id after an equality needs no composite index.
  @override
  Future<List<DailyStats>> dailyStats(String propertyId,
      {required String landlordId, required String fromDay}) async {
    final snap = await _db
        .dailyStatsOf(propertyId)
        .where('landlordId', isEqualTo: landlordId)
        .orderBy(FieldPath.documentId)
        .startAt([fromDay])
        .limit(QueryCaps.dailyStats)
        .get(const GetOptions(source: Source.server));
    return [for (final d in snap.docs) DailyStats.fromMap(d.id, d.data())];
  }

  @override
  Stream<Property?> watchById(String id) =>
      _db.properties.doc(id).snapshots().map((snap) {
        final data = snap.data();
        return data == null ? null : Property.fromMap(snap.id, data);
      });

  @override
  Future<PropertyPage> search(FilterState filters, String text,
      {Object? cursor, int limit = 20}) async {
    final around = planAround(filters);
    if (around != null) {
      return pageAround(
        read: (inner, outer, from) => _ring(around.campus, inner, outer, from,
            nearestFirst: around.maxKm == null, pageSize: nearestPageSize),
        filter: (found) =>
            queryProperties(found, search: text, filters: filters),
        campus: around.campus,
        maxKm: around.maxKm,
        cursor: cursor is AroundCursor ? cursor : null,
        limit: limit,
      );
    }
    final plan = planQuery(filters, text);
    Query<Map<String, dynamic>> query = _db.properties;
    if (plan.university != null) {
      query = query.where('university', isEqualTo: plan.university);
    }
    if (plan.type != null)
      query = query.where('type', isEqualTo: plan.type!.label);
    // Any of the word's spellings; both forms use the same indexes.
    if (plan.keywords.length == 1) {
      query = query.where('keywords', arrayContains: plan.keywords.single);
    } else if (plan.keywords.isNotEmpty) {
      query = query.where('keywords', arrayContainsAny: plan.keywords);
    }
    if (plan.minRent != null) {
      query = query.where('monthlyRent', isGreaterThanOrEqualTo: plan.minRent);
    }
    if (plan.maxRent != null) {
      query = query.where('monthlyRent', isLessThanOrEqualTo: plan.maxRent);
    }
    for (final o in plan.orderBy) {
      query = query.orderBy(o.field, descending: o.descending);
    }

    return _page(
      query,
      cursor: cursor,
      limit: limit,
      filter: (matches) =>
          queryProperties(matches, search: text, filters: filters),
    );
  }

  @override
  Future<PropertyPage> moderationPage({Object? cursor, int limit = 20}) =>
      _page(
        _db.properties
            .orderBy('featured', descending: true)
            .orderBy('createdAt', descending: true),
        cursor: cursor,
        limit: limit,
        filter: (all) => all,
      );

  Future<PropertyPage> _page(
    Query<Map<String, dynamic>> query, {
    required Object? cursor,
    required int limit,
    required List<Property> Function(List<Property> parsed) filter,
  }) {
    return pageSearch<DocumentSnapshot<Map<String, dynamic>>>(
      cursor: cursor is DocumentSnapshot<Map<String, dynamic>> ? cursor : null,
      limit: limit,
      fetch: (after, n) async {
        var page = query.limit(n);
        if (after != null) page = page.startAfterDocument(after);
        return (await page.get()).docs;
      },
      parse: (doc) {
        try {
          final data = doc.data();
          return data == null ? null : Property.fromMap(doc.id, data);
        } catch (_) {
          return null; // malformed document: skip it
        }
      },
      filter: filter,
    );
  }

  @override
  Future<List<Property>> featured({int limit = 10}) async {
    final snap = await _db.properties
        .where('featured', isEqualTo: true)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .get();
    return _parseDocs(snap, Property.fromMap);
  }

  /// The listings of one circle around [campus] (see [aroundQueries]), reading on from [from]. A
  /// search within a distance reads the circle in large pages; with [nearestFirst] it reads only as
  /// far as the nearest listings need, starting at [pageSize] (see [readAround]).
  Future<AroundRead> _ring(
          String campus, double inner, double? outer, Object? from,
          {required bool nearestFirst, required int pageSize}) =>
      readAround<QueryDocumentSnapshot<Map<String, dynamic>>>(
        campus: campus,
        queries: aroundQueries(campus, inner, outer),
        from: from,
        nearestFirst: nearestFirst,
        pageSize: nearestFirst ? pageSize : 100,
        fetch: (query, after, limit) async {
          var page = _around(query).limit(limit);
          if (after != null) page = page.startAfterDocument(after);
          return (await page.get()).docs;
        },
        parse: (doc) {
          try {
            return Property.fromMap(doc.id, doc.data());
          } catch (_) {
            return null; // malformed document: skip it
          }
        },
        value: (doc, field) {
          final v = doc.data()[field];
          return v is num ? v : null;
        },
      );

  // Served by the automatic index on `lat` (both directions) and by `university` + `distanceKm`.
  Query<Map<String, dynamic>> _around(AroundQuery q) {
    Query<Map<String, dynamic>> query = _db.properties;
    if (q.university != null)
      query = query.where('university', isEqualTo: q.university);
    final from = q.from;
    if (from != null) {
      query = q.fromOpen
          ? query.where(q.field, isGreaterThan: from)
          : query.where(q.field, isGreaterThanOrEqualTo: from);
    }
    final to = q.to;
    if (to != null) {
      query = q.toOpen
          ? query.where(q.field, isLessThan: to)
          : query.where(q.field, isLessThanOrEqualTo: to);
    }
    return query.orderBy(q.field, descending: q.descending);
  }

  @override
  Future<List<Property>> candidates(
      {required String university,
      required int budget,
      CandidateSlice slice = CandidateSlice.nearBudget}) async {
    final campus = _db.properties.where('university', isEqualTo: university);
    Future<List<Property>> take(
            Query<Map<String, dynamic>> query, int count) async =>
        _parseDocs(await query.limit(count).get(), Property.fromMap);
    if (budget <= 0) {
      if (slice != CandidateSlice.nearBudget) return const [];
      return take(campus.orderBy('createdAt', descending: true), 30);
    }
    final within = campus.where('monthlyRent', isLessThanOrEqualTo: budget);
    return switch (slice) {
      CandidateSlice.nearBudget =>
        take(within.orderBy('monthlyRent', descending: true), 30),
      CandidateSlice.cheaper => take(within.orderBy('monthlyRent'), 20),
      // Listed for other universities, some of them close to this campus.
      CandidateSlice.elsewhere => take(
          _db.properties
              .where('monthlyRent', isLessThanOrEqualTo: budget)
              .orderBy('monthlyRent', descending: true),
          30),
    };
  }

  /// The listings read to compare rents with, by type and area or university, for as long as the app
  /// runs.
  final _similar = <(PropertyType, String, String), Future<List<Property>>>{};

  Future<List<Property>> _similarBy(
      PropertyType type, String field, String value) {
    final key = (type, field, value);
    return _similar[key] ??= () async {
      try {
        // Equality filters alone, which need no composite index.
        final found = await _db.properties
            .where('type', isEqualTo: type.label)
            .where(field, isEqualTo: value)
            .limit(PriceGuide.readLimit)
            .get();
        return _parseDocs(found, Property.fromMap);
      } catch (_) {
        // A failed read is not remembered.
        _similar.remove(key);
        rethrow;
      }
    }();
  }

  @override
  Future<List<Property>> comparable(Property listing) async {
    final area = listing.area.trim().isEmpty
        ? const <Property>[]
        : await _similarBy(listing.type, 'area', listing.area);
    // The area is enough for a guide: the university is not asked.
    final inArea = PriceGuide.of(listing, area)?.scope == PriceScope.area;
    final university = inArea
        ? const <Property>[]
        : await _similarBy(listing.type, 'university', listing.university);
    final seen = <String>{listing.id};
    return [
      for (final p in [...area, ...university])
        if (seen.add(p.id)) p,
    ];
  }

  @override
  Future<List<Property>> nearest({String? university, int limit = 10}) async {
    if (university != null && Catalog.locationOf(university) != null) {
      AroundCursor? cursor;
      var done = false;
      return pickNearest<Property>(
        limit: limit,
        fetch: (_, n) async {
          // A short answer means the end to pickNearest, so a page cut short is read on.
          final items = <Property>[];
          while (!done && items.length < n) {
            final page = await pageAround(
              // Ten are shown, so the first reads are half a search page's.
              read: (inner, outer, from) => _ring(
                  university, inner, outer, from,
                  nearestFirst: true, pageSize: nearestPageSize ~/ 2),
              filter: (found) => queryProperties(found,
                  filters: FilterState(
                      distanceFrom: university, sortBy: SortBy.distance)),
              campus: university,
              maxKm: null,
              cursor: cursor,
              limit: n - items.length,
            );
            cursor = page.cursor as AroundCursor?;
            done = !page.hasMore;
            items.addAll(page.items);
          }
          return items;
        },
        parse: (p) => p,
      );
    }
    Query<Map<String, dynamic>> query = _db.properties;
    if (university != null)
      query = query.where('university', isEqualTo: university);
    final ordered = query.orderBy('distanceKm');
    return pickNearest<DocumentSnapshot<Map<String, dynamic>>>(
      limit: limit,
      fetch: (after, n) async {
        var page = ordered.limit(n);
        if (after != null) page = page.startAfterDocument(after);
        return (await page.get()).docs;
      },
      parse: (doc) {
        try {
          final data = doc.data();
          return data == null ? null : Property.fromMap(doc.id, data);
        } catch (_) {
          return null; // malformed document: skip it
        }
      },
    );
  }

  @override
  Future<List<Property>> byIds(List<String> ids) async {
    final found = <String, Property>{};
    for (var i = 0; i < ids.length; i += 30) {
      final chunk = ids.skip(i).take(30).toList();
      final snap = await _db.properties
          .where(FieldPath.documentId, whereIn: chunk)
          .limit(chunk.length)
          .get();
      for (final p in _parseDocs(snap, Property.fromMap)) {
        found[p.id] = p;
      }
    }
    // Caller's order is kept; ids whose listing no longer exists are skipped.
    return [
      for (final id in ids)
        if (found[id] != null) found[id]!,
    ];
  }

  @override
  Future<Property?> getById(String id) async {
    final snap = await _db.properties.doc(id).get();
    final data = snap.data();
    return data == null ? null : Property.fromMap(snap.id, data);
  }

  @override
  Future<String> save(Property property, {bool keepBeds = false}) async {
    if (property.id.isEmpty) {
      final ref = _db.properties.doc();
      // The listing and its registry doc go together, so the id is reserved from the start.
      await (_db.batch()
            ..set(ref, property.toMap())
            ..set(_db.propertyIds.doc(ref.id),
                {'landlordId': property.landlordId})
            ..set(_db.privateContactOf(ref.id),
                {'phone': property.landlordPhone}))
          .commit();
      return ref.id;
    }
    // Existing listing: never overwrite server-managed counters.
    final ref = _db.properties.doc(property.id);
    await (_db.batch()
          ..update(ref, property.toEditableMap(keepBeds: keepBeds))
          ..set(
              _db.privateContactOf(ref.id), {'phone': property.landlordPhone}))
        .commit();
    return ref.id;
  }

  @override
  Future<String?> contactPhone(String propertyId) async {
    try {
      final phone =
          (await _db.privateContactOf(propertyId).get()).data()?['phone'];
      return phone is String ? phone : '';
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') return null;
      rethrow;
    }
  }

  // The stays query is allowed whether or not there is a stay; the number is read once there is one.
  @override
  Stream<String?> watchContactPhone(String propertyId, String studentId) => _db
      .stays
      .where('studentId', isEqualTo: studentId)
      .where('propertyId', isEqualTo: propertyId)
      .limit(1)
      .snapshots()
      .asyncMap(
          (s) async => s.docs.isEmpty ? null : await contactPhone(propertyId));

  @override
  Future<void> saveContactPhone(String propertyId, String phone) =>
      _db.privateContactOf(propertyId).set({'phone': phone});

  @override
  Future<void> delete(Property property) async {
    final batch = _db.batch()..delete(_db.properties.doc(property.id));
    // Listings created before the registry have no registry doc: write it in the same batch,
    // so the id stays reserved after the listing is gone.
    final registry = _db.propertyIds.doc(property.id);
    if (!(await registry.get()).exists) {
      batch.set(registry, {'landlordId': property.landlordId});
    }
    await batch.commit();
    // Best-effort: the listing is already gone, so a leftover photo must not fail the delete.
    // Only this landlord's own photos are removed (a crafted photo URL cannot reach other files).
    for (final url in property.photos) {
      if (!url.contains('firebasestorage') &&
          !url.startsWith(_emulatorStoragePrefix)) continue;
      try {
        final ref = _storage.refFromURL(url);
        if (!isOwnedListingPhoto(
          bucket: ref.bucket,
          appBucket: _storage.bucket,
          fullPath: ref.fullPath,
          landlordId: property.landlordId,
        )) {
          continue;
        }
        await ref.delete();
      } catch (_) {}
    }
  }

  @override
  Future<void> setPaused(String propertyId, bool paused) =>
      _db.properties.doc(propertyId).update({'pausedByOwner': paused});

  @override
  Future<void> setAvailability(String propertyId, AvailabilityStatus status,
          {int? availableBeds, String? Function()? availableFrom}) =>
      _db.properties.doc(propertyId).update({
        'availability': status.label,
        if (availableBeds != null) 'availableBeds': availableBeds,
        if (availableFrom != null) 'availableFrom': availableFrom(),
      });

  @override
  Future<void> incrementViews(String propertyId, String uid) async {
    final propRef = _db.properties.doc(propertyId);
    // The marker and the counter go in one batch: the rules allow the counter step only with it.
    final batch = _db.batch()
      ..set(propRef.collection(Col.viewedBy).doc(uid), <String, dynamic>{})
      ..update(propRef, {'views': FieldValue.increment(1)});
    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      // Already counted for this user (the marker exists): nothing to do.
      if (e.code != 'permission-denied') rethrow;
    }
  }

  @override
  Future<List<String>> updateLandlordContact(UserProfile landlord) async {
    final mine = _db.properties
        .where('landlordId', isEqualTo: landlord.id)
        .orderBy(FieldPath.documentId)
        .limit(_wholeListPageSize);
    final docs =
        await readEveryPage<QueryDocumentSnapshot<Map<String, dynamic>>>(
      pageSize: _wholeListPageSize,
      fetch: (after) async =>
          (await (after == null ? mine : mine.startAfterDocument(after)).get())
              .docs,
    );
    // One listing at a time, so an old listing the rules refuse does not block the others. Those
    // that failed are named once every listing has been tried.
    final failed = <String>[];
    for (final d in docs) {
      var complete = true;
      // The private number first: a listing that still carries one keeps it until this has it.
      var stored = false;
      try {
        await saveContactPhone(d.id, landlord.phone);
        stored = true;
      } catch (_) {
        complete = false;
      }
      try {
        await d.reference.update({
          'landlordName': landlord.name,
          if (stored) 'landlordPhone': '',
          'landlordAvatarUrl': landlord.avatarUrl,
        });
      } catch (_) {
        complete = false;
      }
      if (!complete) failed.add(Property.fromMap(d.id, d.data()).title);
    }
    return failed;
  }

  @override
  Future<void> setFeatured(String propertyId, bool featured) =>
      _db.properties.doc(propertyId).update({'featured': featured});

  @override
  Future<String> uploadPhoto({
    required String landlordId,
    required List<int> bytes,
    required String fileName,
  }) async {
    final contentType = imageContentType(fileName);
    if (contentType == null) {
      throw const AppFailure('Please choose a JPG, PNG, WebP or GIF image.',
          code: FailureCodes.photoType);
    }
    if (bytes.length >= _maxPhotoBytes) {
      throw const AppFailure('Photos must be smaller than 8 MB.',
          code: FailureCodes.photoTooLarge);
    }
    final safeName = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final ref = _storage.ref(
        'property_photos/$landlordId/${DateTime.now().millisecondsSinceEpoch}_$safeName');
    // Every upload has a name of its own, so a photo never changes under its address.
    await ref.putData(
        Uint8List.fromList(bytes),
        SettableMetadata(
            contentType: contentType, cacheControl: photoCacheControl));
    return ref.getDownloadURL();
  }

  @override
  Future<void> seedSampleListings(UserProfile owner) async {
    // One batch per listing (listing, registry doc and phone): each stays within the rules'
    // access-call limit.
    for (final p in sampleProperties(owner)) {
      final ref = _db.properties.doc();
      await (_db.batch()
            ..set(ref, p.toMap())
            ..set(_db.propertyIds.doc(ref.id), {'landlordId': p.landlordId})
            ..set(_db.privateContactOf(ref.id), {'phone': p.landlordPhone}))
          .commit();
    }
  }
}

// ---------------------------------------------------------------------------
// Reviews
// ---------------------------------------------------------------------------

class FirestoreReviewRepository implements ReviewRepository {
  FirestoreReviewRepository([FirebaseFirestore? db, FirebaseAuth? auth])
      : _db = db ?? FirebaseFirestore.instance,
        _auth = auth;
  final FirebaseFirestore _db;
  final FirebaseAuth? _auth;

  @override
  Stream<List<Review>> watchForProperty(String propertyId,
          {required int limit}) =>
      _db.reviews
          .where('propertyId', isEqualTo: propertyId)
          .orderBy('createdAt', descending: true)
          .limit(min(limit, QueryCaps.reviews))
          .snapshots()
          .map((s) => _parseDocs(s, Review.fromMap)
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt)));

  // Equality filters alone, which need no composite index. A count costs a read for every thousand
  // reviews it counts.
  @override
  Future<Map<int, int>> starCounts(String propertyId) async {
    const stars = [1, 2, 3, 4, 5];
    final counts = await Future.wait([
      for (final n in stars)
        _db.reviews
            .where('propertyId', isEqualTo: propertyId)
            .where('rating', isEqualTo: n)
            .limit(QueryCaps.reviews)
            .count()
            .get(),
    ]);
    return {
      for (var i = 0; i < stars.length; i++) stars[i]: counts[i].count ?? 0
    };
  }

  @override
  Future<List<Review>> allForProperties(List<String> propertyIds) async {
    // A query takes at most 30 values of `whereIn`.
    final lists = await Future.wait([
      for (var i = 0; i < propertyIds.length; i += 30)
        _readAll(
          _db.reviews.where('propertyId',
              whereIn: propertyIds.skip(i).take(30).toList()),
          Review.fromMap,
        ),
    ]);
    return [for (final list in lists) ...list];
  }

  @override
  Stream<List<Review>> watchRecent({int limit = 100}) => _db.reviews
      .orderBy('createdAt', descending: true)
      .limit(limit)
      .snapshots()
      .map((s) => _parseDocs(s, Review.fromMap));

  @override
  Future<Review?> find(String reviewId) async {
    final data = (await _db.reviews.doc(reviewId).get()).data();
    return data == null ? null : Review.fromMap(reviewId, data);
  }

  @override
  Future<bool> canReview(String propertyId, String userId) async {
    // A query rather than a read by id: the rules answer it when there is no stay, too.
    final stays = await _db.stays
        .where('studentId', isEqualTo: userId)
        .where('propertyId', isEqualTo: propertyId)
        .limit(1)
        .get();
    final now = DateTime.now();
    return stays.docs.any((d) {
      final from = d.data()['fromDay'];
      return from is int && Review.stayHasBegun(from, now);
    });
  }

  @override
  Future<void> add(Review review) async {
    final email = (_auth ?? FirebaseAuth.instance).currentUser?.email;
    if (email == null || email.isEmpty) {
      throw const AppFailure('You are not signed in.',
          code: FailureCodes.notSignedIn);
    }
    final markerRef =
        _db.reviewersOf(review.propertyId).doc(reviewerKey(email));
    final propRef = _db.properties.doc(review.propertyId);
    // One review per student per listing: the id makes a second attempt detectable, and the
    // marker does the same for a new account with an address that already reviewed it.
    final reviewRef =
        _db.reviews.doc(Review.idFor(review.propertyId, review.userId));
    AppFailure? failure;
    await _db.runTransaction((tx) async {
      failure = null; // the body may run again after a retry
      if ((await tx.get(reviewRef)).exists ||
          (await tx.get(markerRef)).exists) {
        failure = const AppFailure('You have already reviewed this property.',
            code: FailureCodes.alreadyReviewed);
        return;
      }
      final propSnap = await tx.get(propRef);
      final data = propSnap.data();
      if (data == null) {
        failure = const AppFailure('This listing is no longer available.',
            code: FailureCodes.listingUnavailable);
        return;
      }
      final prop = Property.fromMap(propSnap.id, data);
      tx.update(propRef, {
        'rating': Review.averageAfterAdding(
            prop.rating, prop.reviewCount, review.rating),
        'reviewCount': prop.reviewCount + 1,
      });
      tx.set(reviewRef, review.toMap());
      tx.set(markerRef, {'uid': review.userId});
    });
    if (failure != null) throw failure!;
  }

  @override
  Future<bool> delete(Review review) async {
    // The author's marker goes with the review, so they can write a new one.
    final markers = await _db
        .reviewersOf(review.propertyId)
        .where('uid', isEqualTo: review.userId)
        .limit(20)
        .get();
    var deleted = false;
    await _db.runTransaction<void>((tx) async {
      deleted = false; // the body may run again after a retry
      final reviewRef = _db.reviews.doc(review.id);
      final stored = (await tx.get(reviewRef)).data();
      // Already removed (the rate limiter reverses its rating itself), or since replaced by a
      // newer review under the same id: changing the rating again would corrupt it.
      if (stored == null) return;
      final current = Review.fromMap(review.id, stored);
      if (current.createdAt != review.createdAt) return;
      deleted = true;
      final propRef = _db.properties.doc(review.propertyId);
      final propSnap = await tx.get(propRef);
      final data = propSnap.data();
      if (data != null) {
        final prop = Property.fromMap(propSnap.id, data);
        tx.update(propRef, {
          'rating': Review.averageAfterRemoving(
              prop.rating, prop.reviewCount, current.rating),
          'reviewCount': prop.reviewCount > 0 ? prop.reviewCount - 1 : 0,
        });
      }
      tx.delete(reviewRef);
      for (final marker in markers.docs) {
        tx.delete(marker.reference);
      }
    });
    return deleted;
  }
}

// ---------------------------------------------------------------------------
// Bookings
// ---------------------------------------------------------------------------

class FirestoreBookingRepository implements BookingRepository {
  FirestoreBookingRepository([FirebaseFirestore? db])
      : _db = db ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;

  List<Booking> _map(QuerySnapshot<Map<String, dynamic>> s) =>
      _parseDocs(s, Booking.fromMap)
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  @override
  Stream<List<Booking>> watchForStudent(String studentId,
          {required int limit}) =>
      _newest(_db.bookings.where('studentId', isEqualTo: studentId), limit);

  @override
  Stream<List<Booking>> watchForLandlord(String landlordId,
          {required int limit}) =>
      _newest(_db.bookings.where('landlordId', isEqualTo: landlordId), limit);

  @override
  Stream<List<Booking>> watchPendingForLandlord(String landlordId,
          {required int limit}) =>
      _newest(
          _db.bookings
              .where('landlordId', isEqualTo: landlordId)
              .where('status', isEqualTo: BookingStatus.pending.label),
          limit);

  @override
  Stream<List<Booking>> watchAcceptedAheadForLandlord(String landlordId,
          {required String fromDay, required int limit}) =>
      _db.bookings
          .where('landlordId', isEqualTo: landlordId)
          .where('status', isEqualTo: BookingStatus.accepted.label)
          .where('date', isGreaterThanOrEqualTo: fromDay)
          .orderBy('date')
          .limit(min(limit, QueryCaps.bookings))
          .snapshots()
          .map(_map);

  @override
  Future<List<Booking>> allForLandlord(String landlordId,
      {String? propertyId}) {
    // The rules need the landlord filter.
    var query = _db.bookings.where('landlordId', isEqualTo: landlordId);
    if (propertyId != null)
      query = query.where('propertyId', isEqualTo: propertyId);
    return _readAll(query, Booking.fromMap);
  }

  @override
  Stream<Booking?> watchById(String bookingId) =>
      _db.bookings.doc(bookingId).snapshots().map((s) {
        final data = s.data();
        return data == null ? null : Booking.fromMap(s.id, data);
      });

  Stream<List<Booking>> _newest(Query<Map<String, dynamic>> query, int limit) =>
      query
          .orderBy('createdAt', descending: true)
          .limit(min(limit, QueryCaps.bookings))
          .snapshots()
          .map(_map);

  @override
  Future<String> create(Booking booking) async {
    final ref = _db.bookings.doc();
    try {
      await ref.set(booking.toMap());
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') throw notAcceptedFailure;
      rethrow;
    }
    return ref.id;
  }

  @override
  Future<List<Booking>> pendingBetween(
      String studentId, String landlordId) async {
    final snap = await _db.bookings
        .where('studentId', isEqualTo: studentId)
        .where('landlordId', isEqualTo: landlordId)
        .where('status', isEqualTo: BookingStatus.pending.label)
        .limit(100)
        .get();
    return _parseDocs(snap, Booking.fromMap);
  }

  @override
  Future<void> updateStatus(String bookingId, BookingStatus status,
      {required String updatedBy,
      String? date,
      String? timeSlot,
      String? rejectReason,
      String? rejectNote}) {
    // Cancel and reject send only the status: the rules refuse date or time changes with them.
    final reschedules =
        status != BookingStatus.cancelled && status != BookingStatus.rejected;
    return _db.bookings.doc(bookingId).update({
      'status': status.label,
      'updatedBy': updatedBy,
      if (reschedules && date != null) 'date': date,
      if (reschedules && timeSlot != null) 'timeSlot': timeSlot,
      // Only a rejection carries a reason (the rules refuse it with anything else).
      if (status == BookingStatus.rejected &&
          rejectReason != null &&
          rejectReason.isNotEmpty) ...{
        'rejectReason': rejectReason,
        if (rejectNote != null && rejectNote.trim().isNotEmpty)
          'rejectNote': rejectNote.trim(),
      },
    });
  }
}

// ---------------------------------------------------------------------------
// Chat
// ---------------------------------------------------------------------------

class FirestoreChatRepository implements ChatRepository {
  FirestoreChatRepository([FirebaseFirestore? db])
      : _db = db ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;

  List<ChatMessage> _oldestFirst(QuerySnapshot<Map<String, dynamic>> s) =>
      _parseDocs(s, ChatMessage.fromMap)
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  @override
  Stream<List<Conversation>> watchConversations(String uid,
          {required int limit}) =>
      _db.conversations
          .where('participants', arrayContains: uid)
          .orderBy('updatedAt', descending: true)
          .limit(min(limit, QueryCaps.conversations))
          .snapshots()
          .map((s) => _parseDocs(s, Conversation.fromMap));

  @override
  Stream<List<ChatMessage>> watchThread(String uid, String threadId,
          {required int limit}) =>
      _db.messages
          .where('participants', arrayContains: uid)
          .where('threadId', isEqualTo: threadId)
          .orderBy('createdAt', descending: true)
          .limit(min(limit, QueryCaps.messages))
          // With metadata changes, so that the server confirming a sent message is heard.
          .snapshots(includeMetadataChanges: true)
          .map((s) {
        final unconfirmed = {
          for (final d in s.docs)
            if (d.metadata.hasPendingWrites) d.id,
        };
        return [
          for (final m in _oldestFirst(s))
            unconfirmed.contains(m.id) ? m.copyWith(pending: true) : m
        ];
      });

  @override
  Stream<List<ChatMessage>> watchUnread(String uid, {required int limit}) =>
      _db.messages
          .where('receiverId', isEqualTo: uid)
          .where('read', isEqualTo: false)
          .limit(min(limit, QueryCaps.messages))
          .snapshots()
          .map(_oldestFirst);

  @override
  Stream<List<BlockedUser>> watchBlocked(String uid) => _db
      .blockedOf(uid)
      .snapshots()
      .map((s) => _parseDocs(s, BlockedUser.fromMap));

  @override
  Future<void> block(String uid, BlockedUser other) =>
      _db.blockedOf(uid).doc(other.id).set(other.toMap());

  @override
  Future<void> unblock(String uid, String otherId) =>
      _db.blockedOf(uid).doc(otherId).delete();

  @override
  Future<void> send(ChatMessage message) async {
    try {
      // A second write under the same id is an update, which the rules refuse to the sender.
      await _db.messages
          .doc(message.id.isEmpty ? null : message.id)
          .set(message.toMap());
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') throw notAcceptedFailure;
      rethrow;
    }
  }

  @override
  Future<ChatContact?> contact(
      {required String landlordId, required String studentId}) async {
    // A query rather than a read by id: the rules answer it when there is no record, too.
    final snap = await _db.contacts
        .where('landlordId', isEqualTo: landlordId)
        .where('studentId', isEqualTo: studentId)
        .limit(1)
        .get();
    return snap.docs.isEmpty
        ? null
        : ChatContact.fromMap(snap.docs.first.data());
  }

  @override
  Future<void> deleteMessage(String messageId) =>
      _db.messages.doc(messageId).delete();

  @override
  Future<void> markThreadRead(String threadId, String uid) async {
    // Equality-only query (no composite index needed); the rules allow queries
    // constrained to the user's own messages.
    final unread = await _db.messages
        .where('receiverId', isEqualTo: uid)
        .where('threadId', isEqualTo: threadId)
        .where('read', isEqualTo: false)
        .limit(450)
        .get();
    if (unread.docs.isEmpty) return;
    final batch = _db.batch();
    for (final d in unread.docs) {
      batch.update(d.reference, {'read': true});
    }
    await batch.commit();
  }
}

// ---------------------------------------------------------------------------
// Notifications
// ---------------------------------------------------------------------------

class FirestoreNotificationRepository implements NotificationRepository {
  FirestoreNotificationRepository([FirebaseFirestore? db])
      : _db = db ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;

  @override
  Stream<List<AppNotification>> watch(String uid, {required int limit}) => _db
      .notificationsOf(uid)
      .orderBy('createdAt', descending: true)
      .limit(min(limit, QueryCaps.notifications))
      .snapshots()
      .map((s) => _parseDocs(s, AppNotification.fromMap));

  @override
  Future<void> markRead(String uid, String notificationId) =>
      _db.notificationsOf(uid).doc(notificationId).update({'read': true});

  @override
  Future<void> markAllRead(String uid) async {
    final unread = await _db
        .notificationsOf(uid)
        .where('read', isEqualTo: false)
        .limit(450)
        .get();
    if (unread.docs.isEmpty) return;
    final batch = _db.batch();
    for (final d in unread.docs) {
      batch.update(d.reference, {'read': true});
    }
    await batch.commit();
  }

  @override
  Future<void> delete(String uid, String notificationId) =>
      _db.notificationsOf(uid).doc(notificationId).delete();

  @override
  Future<void> deleteAllBefore(String uid, int millis) async {
    // A batch holds 500 writes at most, so a long inbox goes a batch at a time.
    const batchSize = 450;
    final older = _db
        .notificationsOf(uid)
        .where('createdAt', isLessThan: millis)
        .limit(batchSize);
    while (true) {
      final page = await older.get();
      if (page.docs.isEmpty) return;
      final batch = _db.batch();
      for (final d in page.docs) {
        batch.delete(d.reference);
      }
      await batch.commit();
      if (page.docs.length < batchSize) return;
    }
  }
}

// ---------------------------------------------------------------------------
// Devices
// ---------------------------------------------------------------------------

class FirestoreDeviceRepository implements DeviceRepository {
  FirestoreDeviceRepository([FirebaseFirestore? db, FirebaseAuth? auth])
      : _db = db ?? FirebaseFirestore.instance,
        _auth = auth;
  final FirebaseFirestore _db;
  final FirebaseAuth? _auth;

  @override
  Future<void> register(String uid, String token, String platform) async {
    final user = (_auth ?? FirebaseAuth.instance).currentUser;
    if (user == null || user.uid != uid) return;
    // When this sign-in happened, in whole seconds, as the rules see it. The functions drop a
    // registration older than the account's last revocation (such as a password reset).
    final authTime = (await user.getIdTokenResult()).claims?['auth_time'];
    if (authTime is! num) return;
    await _db.devicesOf(uid).doc(token).set({
      'token': token,
      'platform': platform,
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
      'authTime': authTime.toInt(),
    });
  }

  @override
  Future<void> unregister(String uid, String token) =>
      _db.devicesOf(uid).doc(token).delete();
}

// ---------------------------------------------------------------------------
// Verification
// ---------------------------------------------------------------------------

class FirestoreVerificationRepository implements VerificationRepository {
  FirestoreVerificationRepository(
      {FirebaseFirestore? db, FirebaseStorage? storage})
      : _db = db ?? FirebaseFirestore.instance,
        _storage = storage ?? FirebaseStorage.instance;

  final FirebaseFirestore _db;
  final FirebaseStorage _storage;

  static Verification? _record(DocumentSnapshot<Map<String, dynamic>> s) {
    final data = s.data();
    return data == null ? null : Verification.fromMap(s.id, data);
  }

  static bool _enforced(DocumentSnapshot<Map<String, dynamic>> s) =>
      s.data()?['enforced'] == true;

  @override
  Stream<Verification?> watch(String userId) => _db.verifications
      .doc(userId)
      // With metadata changes, so that the server confirming "no record" is heard after the
      // cache has already said so.
      .snapshots(includeMetadataChanges: true)
      // "Missing" from an offline cache is not proof: only the server can say so.
      .where((s) => s.exists || !s.metadata.isFromCache)
      .map(_record);

  @override
  Future<Verification?> find(String userId) async =>
      _record(await _db.verifications.doc(userId).get());

  @override
  Stream<bool> watchEnforced() =>
      _db.verificationConfig.snapshots().map(_enforced);

  @override
  Future<bool> isEnforced() async =>
      _enforced(await _db.verificationConfig.get());

  @override
  Future<String> uploadDocument({
    required String userId,
    required String fileName,
    required List<int> bytes,
  }) async {
    final contentType = imageContentType(fileName);
    if (contentType == null) {
      throw const AppFailure('Please choose a JPG, PNG, WebP or GIF image.',
          code: FailureCodes.photoType);
    }
    if (bytes.length >= Verification.maxDocumentBytes) {
      throw const AppFailure('Photos must be smaller than 8 MB.',
          code: FailureCodes.photoTooLarge);
    }
    final safeName = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final path = '${Verification.documentFolder}/$userId/$safeName';
    try {
      // No download link is asked for: only administrators read these, through [documentBytes].
      await _storage.ref(path).putData(Uint8List.fromList(bytes),
          SettableMetadata(contentType: contentType));
    } on FirebaseException catch (e) {
      if (e.code == 'unauthorized') throw verificationRefusedFailure;
      rethrow;
    }
    return path;
  }

  @override
  Future<void> submit(Verification verification) async {
    try {
      await _db.verifications
          .doc(verification.userId)
          .set(verification.toMap());
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') throw verificationRefusedFailure;
      rethrow;
    }
  }

  @override
  Future<Uint8List?> documentBytes(String path) async {
    try {
      return await _storage.ref(path).getData(Verification.maxDocumentBytes);
    } on FirebaseException catch (e) {
      if (e.code == 'object-not-found') return null;
      rethrow;
    }
  }
}

// ---------------------------------------------------------------------------
// Reports and admin
// ---------------------------------------------------------------------------

class FirestoreReportRepository implements ReportRepository {
  FirestoreReportRepository([FirebaseFirestore? db])
      : _db = db ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;

  @override
  Future<void> submit(Report report) async {
    try {
      // The id is derived here, so a report can only ever be filed under the reporter's own id.
      await _db.reports
          .doc(Report.idFor(report.propertyId, report.reporterId))
          .set(report.toMap());
    } on FirebaseException catch (e) {
      // The rules refuse a second report for the same listing.
      if (e.code == 'permission-denied') {
        throw const AppFailure('You have already reported this listing.',
            code: FailureCodes.alreadyReported);
      }
      throw const AppFailure('Could not send your report. Please try again.',
          code: FailureCodes.reportNotSent);
    }
  }

  /// The newest [limit] reports of [collection] with one of [statuses] (the `status`, `createdAt`
  /// indexes).
  Stream<List<T>> _watch<T>(
    CollectionReference<Map<String, dynamic>> collection,
    List<String> statuses,
    int limit,
    T Function(String id, Map<String, dynamic> data) parse,
  ) =>
      (statuses.length == 1
              ? collection.where('status', isEqualTo: statuses.single)
              : collection.where('status', whereIn: statuses))
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .snapshots()
          .map((s) => _parseDocs(s, parse));

  @override
  Stream<List<Report>> watchOpen({int limit = PageSizes.reports}) =>
      _watch(_db.reports, const ['open'], limit, Report.fromMap);

  @override
  Stream<List<Report>> watchResolved({int limit = PageSizes.resolvedReports}) =>
      _watch(_db.reports, const ['resolved'], limit, Report.fromMap);

  @override
  Future<void> resolve(String reportId) =>
      _db.reports.doc(reportId).update({'status': 'resolved'});

  @override
  Future<void> submitMessage(MessageReport report) async {
    try {
      await _db.messageReports
          .doc(MessageReport.idFor(report.messageId, report.reporterId))
          .set(report.toMap());
    } on FirebaseException catch (e) {
      // The rules refuse a second report and a report the server does not accept, so the reason is not known.
      if (e.code == 'permission-denied') {
        throw const AppFailure(
            'This message was already reported, or it cannot be reported now.',
            code: FailureCodes.messageAlreadyReported);
      }
      throw const AppFailure('Could not send your report. Please try again.',
          code: FailureCodes.reportNotSent);
    }
  }

  @override
  Stream<List<MessageReport>> watchOpenMessages(
          {int limit = PageSizes.reports}) =>
      _watch(_db.messageReports, const ['open'], limit, MessageReport.fromMap);

  @override
  Stream<List<MessageReport>> watchClosedMessages(
          {int limit = PageSizes.resolvedReports}) =>
      _watch(_db.messageReports, const ['resolved', 'dismissed'], limit,
          MessageReport.fromMap);

  @override
  Future<void> resolveMessage(String reportId) =>
      _db.messageReports.doc(reportId).update({'status': 'resolved'});

  @override
  Future<void> dismissMessage(String reportId) =>
      _db.messageReports.doc(reportId).update({'status': 'dismissed'});

  @override
  Future<void> submitReview(ReviewReport report) async {
    try {
      await _db.reviewReports
          .doc(ReviewReport.idFor(report.reviewId, report.reporterId))
          .set(report.toMap());
    } on FirebaseException catch (e) {
      // The rules refuse a second report and a report the server does not accept, so the reason is not known.
      if (e.code == 'permission-denied') {
        throw const AppFailure(
            'This review was already reported, or it cannot be reported now.',
            code: FailureCodes.reviewAlreadyReported);
      }
      throw const AppFailure('Could not send your report. Please try again.',
          code: FailureCodes.reportNotSent);
    }
  }

  @override
  Stream<List<ReviewReport>> watchOpenReviews(
          {int limit = PageSizes.reports}) =>
      _watch(_db.reviewReports, const ['open'], limit, ReviewReport.fromMap);

  @override
  Stream<List<ReviewReport>> watchResolvedReviews(
          {int limit = PageSizes.resolvedReports}) =>
      _watch(
          _db.reviewReports, const ['resolved'], limit, ReviewReport.fromMap);

  @override
  Future<void> resolveReview(String reportId) async {
    final report = _db.reviewReports.doc(reportId);
    try {
      await report.update({'status': 'resolved'});
    } on FirebaseException {
      // The server removes a report with its review, possibly before this: nothing is left to resolve.
      if ((await report.get()).exists) rethrow;
    }
  }

  @override
  Future<void> submitBooking(BookingReport report) async {
    try {
      await _db.bookingReports
          .doc(BookingReport.idFor(report.bookingId, report.reporterId))
          .set(report.toMap());
    } on FirebaseException catch (e) {
      // The rules refuse a second report and a report the server does not accept, so the reason is not known.
      if (e.code == 'permission-denied') {
        throw const AppFailure(
            'This request was already reported, or it cannot be reported now.',
            code: FailureCodes.bookingAlreadyReported);
      }
      throw const AppFailure('Could not send your report. Please try again.',
          code: FailureCodes.reportNotSent);
    }
  }

  @override
  Stream<List<BookingReport>> watchOpenBookings(
          {int limit = PageSizes.reports}) =>
      _watch(_db.bookingReports, const ['open'], limit, BookingReport.fromMap);

  @override
  Stream<List<BookingReport>> watchClosedBookings(
          {int limit = PageSizes.resolvedReports}) =>
      _watch(_db.bookingReports, const ['resolved', 'dismissed'], limit,
          BookingReport.fromMap);

  @override
  Future<void> resolveBooking(String reportId) =>
      _db.bookingReports.doc(reportId).update({'status': 'resolved'});

  @override
  Future<void> dismissBooking(String reportId) =>
      _db.bookingReports.doc(reportId).update({'status': 'dismissed'});
}

/// What an account sees when the server refuses its documents or its submission.
const verificationRefusedFailure = AppFailure(
  'Your documents could not be submitted. Check your verification status and try again.',
  code: FailureCodes.verificationRefused,
);

/// What a blocked or limited account sees when the server refuses a message or request.
const notAcceptedFailure = AppFailure(
  'Not sent. This person may not be accepting your messages, or your account is temporarily limited.',
  code: FailureCodes.notAccepted,
);

class FirestoreAdminRepository implements AdminRepository {
  FirestoreAdminRepository([FirebaseFirestore? db])
      : _db = db ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;

  @override
  Future<bool> isAdmin(String uid) async =>
      (await _db.admins.doc(uid).get()).exists;

  @override
  Future<AdminOverviewStats> overviewStats() async {
    Future<int> countOf(Query<Map<String, dynamic>> q) async =>
        (await q.count().get()).count ?? 0;

    final results = await Future.wait<Object>([
      counts(),
      breakdown(),
      countOf(_db.properties.where('hidden', isEqualTo: true)),
      countOf(_db.properties.where('paused', isEqualTo: true)),
    ]);
    final totals = results[0] as AdminCounts;
    final stats = results[1] as AdminBreakdown;
    return AdminOverviewStats(
      students: stats.students,
      landlords: stats.landlords,
      admins: totals.users - stats.students - stats.landlords,
      suspended: stats.suspended,
      listings: totals.properties,
      hiddenListings: results[2] as int,
      pausedListings: results[3] as int,
      featuredListings: stats.featuredListings,
      bookingsByStatus: stats.bookingsByStatus,
      openReports: totals.openReports,
    );
  }

  @override
  Future<AdminCounts> counts() async {
    Future<int> countOf(Query<Map<String, dynamic>> q) async =>
        (await q.count().get()).count ?? 0;

    final n = await Future.wait<int>([
      countOf(_db.users),
      countOf(_db.properties),
      countOf(_db.bookings),
      countOf(_db.reviews),
      countOf(_db.reports.where('status', isEqualTo: 'open')),
      countOf(_db.messageReports.where('status', isEqualTo: 'open')),
      countOf(_db.reviewReports.where('status', isEqualTo: 'open')),
      countOf(_db.bookingReports.where('status', isEqualTo: 'open')),
    ]);
    return AdminCounts(
      users: n[0],
      properties: n[1],
      bookings: n[2],
      reviews: n[3],
      // Listing, message, review and request reports together.
      openReports: n[4] + n[5] + n[6] + n[7],
    );
  }

  @override
  Future<AdminBreakdown> breakdown() async {
    Future<int> countOf(Query<Map<String, dynamic>> q) async =>
        (await q.count().get()).count ?? 0;

    Future<Map<K, int>> countEach<K>(
        List<K> keys, Query<Map<String, dynamic>> Function(K) query) async {
      final n = await Future.wait(keys.map((k) => countOf(query(k))));
      return {for (var i = 0; i < keys.length; i++) keys[i]: n[i]};
    }

    final results = await Future.wait<Object>([
      Future.wait<int>([
        countOf(_db.users.where('role', isEqualTo: UserRole.student.value)),
        countOf(_db.users.where('role', isEqualTo: UserRole.landlord.value)),
        countOf(_db.suspensions),
        countOf(_db.verifications
            .where('status', isEqualTo: VerificationStatus.pending.value)),
        countOf(_db.reports.where('status', isEqualTo: 'open')),
        countOf(_db.messageReports.where('status', isEqualTo: 'open')),
        countOf(_db.properties.where('featured', isEqualTo: true)),
        countOf(_db.reviewReports.where('status', isEqualTo: 'open')),
        countOf(_db.bookingReports.where('status', isEqualTo: 'open')),
      ]),
      countEach<BookingStatus>(BookingStatus.values,
          (s) => _db.bookings.where('status', isEqualTo: s.label)),
      countEach<AvailabilityStatus>(AvailabilityStatus.values,
          (a) => _db.properties.where('availability', isEqualTo: a.label)),
      countEach<String>(Catalog.selectableUniversities,
          (u) => _db.properties.where('university', isEqualTo: u)),
    ]);
    final n = results[0] as List<int>;
    return AdminBreakdown(
      students: n[0],
      landlords: n[1],
      suspended: n[2],
      pendingVerifications: n[3],
      openListingReports: n[4],
      openMessageReports: n[5],
      featuredListings: n[6],
      openReviewReports: n[7],
      openBookingReports: n[8],
      bookingsByStatus: results[1] as Map<BookingStatus, int>,
      listingsByAvailability: results[2] as Map<AvailabilityStatus, int>,
      listingsByUniversity: results[3] as Map<String, int>,
    );
  }

  @override
  Future<List<AdminUser>> users({int limit = 500, String query = ''}) async {
    final results = await Future.wait([
      _db.users.orderBy('name').limit(limit).get(),
      _db.verifications.limit(limit).get(),
      _db.suspensions.limit(limit).get(),
    ]);
    final verifications = {
      for (final v in _parseDocs(results[1], Verification.fromMap)) v.userId: v,
    };
    final suspensions = {
      for (final x in _parseDocs(results[2], Suspension.fromMap)) x.userId: x,
    };
    return [
      for (final profile in _parseDocs(results[0], UserProfile.fromMap))
        if (query.trim().isEmpty ||
            [profile.name, profile.email, profile.phone]
                .join(' ')
                .toLowerCase()
                .contains(query.trim().toLowerCase()))
          AdminUser(
            profile: profile,
            verification: verifications[profile.id],
            suspension: suspensions[profile.id],
          ),
    ];
  }

  @override
  Future<Map<String, String>> names(Iterable<String> ids) async {
    final wanted = {
      for (final id in ids)
        if (id.isNotEmpty) id,
    }.toList();
    // A query takes at most 30 values of `whereIn`.
    final pages = await Future.wait([
      for (var i = 0; i < wanted.length; i += 30)
        _db.users
            .where(FieldPath.documentId,
                whereIn: wanted.skip(i).take(30).toList())
            .get(),
    ]);
    return {
      for (final page in pages)
        for (final profile in _parseDocs(page, UserProfile.fromMap))
          profile.id: profile.name,
    };
  }

  @override
  Future<UserActivity> activityFor(AdminUser user) async {
    final landlord = user.profile.role == UserRole.landlord;
    final bookings = await _db.bookings
        .where(landlord ? 'landlordId' : 'studentId', isEqualTo: user.id)
        .limit(50)
        .get();
    final listings = landlord
        ? _parseDocs(
            await _db.properties
                .where('landlordId', isEqualTo: user.id)
                .limit(50)
                .get(),
            Property.fromMap)
        : <Property>[];
    final reports = landlord
        ? _parseDocs(
            await _db.reports
                .where('landlordId', isEqualTo: user.id)
                .limit(50)
                .get(),
            Report.fromMap)
        : <Report>[];
    final reviews = landlord
        ? <Review>[]
        : _parseDocs(
            await _db.reviews
                .where('userId', isEqualTo: user.id)
                .limit(50)
                .get(),
            Review.fromMap);
    return UserActivity(
      bookings: _parseDocs(bookings, Booking.fromMap)
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
      listings: listings,
      reports: reports,
      reviews: reviews,
    );
  }

  @override
  Future<AdminUser?> user(String userId) async {
    final results = await Future.wait([
      _db.users.doc(userId).get(),
      _db.verifications.doc(userId).get(),
      _db.suspensions.doc(userId).get(),
    ]);
    final data = results[0].data();
    if (data == null) return null;
    final record = results[1].data();
    final suspended = results[2].data();
    return AdminUser(
      profile: UserProfile.fromMap(userId, data),
      verification:
          record == null ? null : Verification.fromMap(userId, record),
      suspension:
          suspended == null ? null : Suspension.fromMap(userId, suspended),
    );
  }

  @override
  Stream<VerificationFlags?> watchVerificationFlags(String userId) =>
      _db.verificationFlags.doc(userId).snapshots().map((s) {
        final data = s.data();
        return data == null ? null : VerificationFlags.fromMap(s.id, data);
      });

  /// One status at a time uses the `status`, `submittedAt` indexes.
  @override
  Stream<List<Verification>> watchVerifications(
      {VerificationStatus? status, int limit = PageSizes.verifications}) {
    final Query<Map<String, dynamic>> query = status == null
        ? _db.verifications.orderBy('submittedAt', descending: true)
        : _db.verifications.where('status', isEqualTo: status.value).orderBy(
            'submittedAt',
            descending: status != VerificationStatus.pending);
    return query
        .limit(limit)
        .snapshots()
        .map((s) => _parseDocs(s, Verification.fromMap));
  }

  @override
  Future<Map<VerificationStatus, int>> verificationCounts() async {
    const statuses = [
      VerificationStatus.pending,
      VerificationStatus.approved,
      VerificationStatus.resubmit,
      VerificationStatus.rejected,
      VerificationStatus.revoked,
      VerificationStatus.expired,
    ];
    final counts = await Future.wait([
      for (final s in statuses)
        _db.verifications.where('status', isEqualTo: s.value).count().get(),
    ]);
    return {
      for (var i = 0; i < statuses.length; i++)
        statuses[i]: counts[i].count ?? 0
    };
  }

  @override
  Future<void> setVerificationEnforced(bool enforced,
      {required String adminId}) async {
    final batch = _db.batch()
      ..set(_db.verificationConfig, {'enforced': enforced});
    _addLog(
      batch,
      adminId,
      enforced
          ? AdminAction.verificationEnforced
          : AdminAction.verificationNotEnforced,
      Col.verificationDoc,
      '',
    );
    await batch.commit();
  }

  @override
  Future<void> setVerification(Verification verification,
      {required String adminId}) async {
    final action = switch (verification.status) {
      VerificationStatus.approved => AdminAction.verificationApproved,
      VerificationStatus.resubmit => AdminAction.verificationResubmit,
      VerificationStatus.rejected => AdminAction.verificationRejected,
      VerificationStatus.revoked => AdminAction.verificationRevoked,
      // Only the functions mark an approval expired.
      VerificationStatus.none ||
      VerificationStatus.pending ||
      VerificationStatus.expired =>
        throw ArgumentError(
            'Not an administrator decision: ${verification.status.value}'),
    };
    final batch = _db.batch()
      ..set(_db.verifications.doc(verification.userId), verification.toMap());
    _addLog(batch, adminId, action, verification.userId, verification.fullName);
    await batch.commit();
  }

  @override
  Future<void> suspend(String userId,
      {required String reason,
      required String adminId,
      String summary = ''}) async {
    final suspension = Suspension(
      userId: userId,
      reason: reason,
      adminId: adminId,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    final batch = _db.batch()
      ..set(_db.suspensions.doc(userId), suspension.toMap());
    _addLog(batch, adminId, AdminAction.userSuspended, userId, summary);
    await batch.commit();
  }

  @override
  Future<void> restore(String userId,
      {required String adminId, String summary = ''}) async {
    final batch = _db.batch()..delete(_db.suspensions.doc(userId));
    _addLog(batch, adminId, AdminAction.userRestored, userId, summary);
    await batch.commit();
  }

  @override
  Future<void> setInspection(Property listing, Inspection? inspection,
      {required String adminId}) async {
    final ref = _db.properties.doc(listing.id);
    AppFailure? failure;
    await _db.runTransaction<void>((tx) async {
      failure = null; // the body may run again after a retry
      final data = (await tx.get(ref)).data();
      if (data == null) {
        failure = const AppFailure('This listing is no longer available.',
            code: FailureCodes.listingUnavailable);
        return;
      }
      final stored = Property.fromMap(ref.id, data);
      if (inspection == null) {
        if (!data.containsKey('inspection')) return;
      } else if (!stored.isSamePlaceAs(listing)) {
        // The owner changed it since the administrator saw it: the mark would vouch for something else.
        failure = const AppFailure(
          'This listing changed since it was loaded. Check it again before marking it.',
          code: FailureCodes.listingChanged,
        );
        return;
      }
      tx.update(
          ref, {'inspection': inspection?.toMap() ?? FieldValue.delete()});
      tx.set(
        _db.adminLog.doc(),
        AdminLogEntry(
          adminId: adminId,
          action: inspection == null
              ? AdminAction.listingInspectionRemoved
              : AdminAction.listingInspected,
          targetId: listing.id,
          summary: inspection == null
              ? stored.title
              : '${stored.title} · ${inspection.date} · ${inspection.note}',
          createdAt: DateTime.now().millisecondsSinceEpoch,
        ).toMap(),
      );
    });
    if (failure != null) throw failure!;
  }

  @override
  Future<List<Booking>> bookings({int limit = 200}) async => _parseDocs(
      await _db.bookings
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .get(),
      Booking.fromMap);

  @override
  Future<void> deleteBooking(Booking booking, {required String adminId}) async {
    final batch = _db.batch()..delete(_db.bookings.doc(booking.id));
    _addLog(batch, adminId, AdminAction.bookingDeleted, booking.id,
        booking.propertyTitle);
    await batch.commit();
  }

  @override
  Stream<List<AdminLogEntry>> watchLog({int limit = 100}) => _db.adminLog
      .orderBy('createdAt', descending: true)
      .limit(limit)
      .snapshots()
      .map((s) => _parseDocs(s, AdminLogEntry.fromMap));

  @override
  Future<void> log(AdminLogEntry entry) => _db.adminLog.add(entry.toMap());

  void _addLog(WriteBatch batch, String adminId, AdminAction action,
      String targetId, String summary) {
    batch.set(
      _db.adminLog.doc(),
      AdminLogEntry(
        adminId: adminId,
        action: action,
        targetId: targetId,
        summary: summary,
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ).toMap(),
    );
  }
}
