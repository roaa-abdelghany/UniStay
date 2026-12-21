// The listings area served by the UniStay API: what is asked, what is read back, what is written, and what
// is still left to Firestore.
import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

import 'fakes.dart';

/// A Firestore stand-in that notes which calls reach it.
class _Fallback extends FakePropertyRepository {
  final calls = <String>[];

  @override
  Future<PropertyPage> search(FilterState filters, String text, {Object? cursor, int limit = 20}) async {
    calls.add('search');
    return const PropertyPage(items: [], hasMore: false);
  }

  @override
  Future<void> seedSampleListings(UserProfile owner) async => calls.add('seedSampleListings');
}

Map<String, dynamic> _json(String id, {String title = 'Sunny room', int rent = 3000}) => {
      'id': id,
      'title': title,
      'monthlyRent': rent,
      'type': 'Private Room',
      'gender': 'Any',
      'availability': 'Few spaces left',
      'availableBeds': 1,
      'photos': ['https://img.example.test/a.jpg'],
      'landlordId': 'l1',
      'createdAt': 5,
      'hidden': false,
      'paused': false,
    };

http.Response _ok(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

http.Response _err(int status, String code, String message) => _ok({'error': {'code': code, 'message': message}}, status);

void main() {
  group('ApiConfig', () {
    test('is off unless a url and an area are given', () {
      expect(ApiConfig.off.uses('listings'), isFalse);
      expect(ApiConfig.parse('', 'listings').uses('listings'), isFalse);
      expect(ApiConfig.parse('https://api.example.test', '').uses('listings'), isFalse);
      expect(ApiConfig.parse('https://api.example.test/', ' Listings , chat ').uses('listings'), isTrue);
      expect(ApiConfig.parse('https://api.example.test/', 'chat').uses('listings'), isFalse);
      expect(ApiConfig.parse('https://api.example.test///', 'listings').baseUrl, 'https://api.example.test');
    });
  });

  group('ApiClient', () {
    test('sends the Firebase token and JSON, and reads the answer', () async {
      late http.BaseRequest seen;
      String? body;
      final client = ApiClient(
        baseUrl: 'https://api.example.test/',
        token: () async => 'tok',
        client: MockClient((r) async {
          seen = r;
          body = r.body;
          return _ok({'ok': true});
        }),
      );
      expect(await client.post('/v1/x', {'a': 1}), {'ok': true});
      expect(seen.url.toString(), 'https://api.example.test/v1/x');
      expect(seen.headers['authorization'], 'Bearer tok');
      expect(seen.headers['content-type'], 'application/json');
      expect(jsonDecode(body!), {'a': 1});
      await client.get('/v1/y', query: {'q': 'a b'});
      expect(seen.url.toString(), 'https://api.example.test/v1/y?q=a+b');
    });

    test('sends no token when signed out', () async {
      late http.BaseRequest seen;
      final client = ApiClient(baseUrl: 'https://a.test', token: () async => null, client: MockClient((r) async {
        seen = r;
        return _ok([]);
      }));
      await client.get('/v1/listings');
      expect(seen.headers.containsKey('authorization'), isFalse);
    });

    test('turns the API\'s refusals into exceptions with the same codes', () async {
      final client = ApiClient(baseUrl: 'https://a.test', token: () async => null, client: MockClient((r) async {
        return switch (r.url.path) {
          '/v1/nf' => _err(404, 'not-found', 'No such listing.'),
          '/v1/plain' => _ok({'statusCode': 500, 'message': 'Internal server error'}, 500),
          _ => http.Response('<html>', 502),
        };
      }));
      await expectLater(client.get('/v1/nf'), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'not-found').having((e) => e.notFound, 'nf', isTrue)));
      await expectLater(client.get('/v1/plain'), throwsA(isA<ApiException>().having((e) => e.message, 'm', 'Internal server error')));
      await expectLater(client.get('/v1/html'), throwsA(isA<ApiException>().having((e) => e.status, 's', 502)));
    });

    test('a server that cannot be reached is a network failure the screens know', () async {
      final client = ApiClient(baseUrl: 'https://a.test', token: () async => null, client: MockClient((r) async => throw http.ClientException('offline')));
      try {
        await client.get('/v1/x');
        fail('should throw');
      } on ApiException catch (e) {
        expect(e.isNetwork, isTrue);
        expect(e.toFailure().code, FailureCodes.networkFailed);
      }
    });

    test('a slow server times out', () async {
      final client = ApiClient(
        baseUrl: 'https://a.test',
        token: () async => null,
        timeout: const Duration(milliseconds: 20),
        client: MockClient((r) => Completer<http.Response>().future),
      );
      await expectLater(client.get('/v1/x'), throwsA(isA<ApiException>().having((e) => e.isNetwork, 'network', isTrue)));
    });
  });

  group('ApiPropertyRepository', () {
    late _Fallback fallback;
    late List<http.Request> requests;
    late http.Response Function(http.Request) answer;
    late ApiPropertyRepository repo;

    setUp(() {
      fallback = _Fallback();
      requests = [];
      answer = (_) => _ok({'total': 0, 'items': []});
      repo = ApiPropertyRepository(
        ApiClient(baseUrl: 'https://a.test', token: () async => 't', client: MockClient((r) async {
          requests.add(r);
          return answer(r);
        })),
        fallback,
        pollEvery: const Duration(milliseconds: 30),
      );
    });

    test('the filters become the API\'s query', () {
      final q = ApiPropertyRepository.queryFor(
        const FilterState(
          university: 'Cairo University, Giza',
          minRent: 2000,
          maxRent: 5000,
          type: PropertyType.privateRoom,
          gender: GenderPref.female,
          furnished: FurnishedFilter.furnished,
          minRooms: 2,
          maxDistance: 3,
          amenities: ['WiFi', 'AC'],
          sortBy: SortBy.priceAsc,
          moveIn: '2027-02-01',
        ),
        ' garden ',
        offset: 20,
      );
      expect(q, {
        'limit': '20', 'offset': '20', 'sort': 'price_asc', 'q': 'garden', 'university': 'Cairo University, Giza',
        'minRent': '2000', 'maxRent': '5000', 'type': 'Private Room', 'gender': 'Female', 'furnished': 'true',
        'minRooms': '2', 'maxDistance': '3.0', 'amenities': 'WiFi,AC', 'moveIn': '2027-02-01',
      });
      expect(ApiPropertyRepository.queryFor(FilterState.defaults, '').keys.toSet(), {'limit', 'offset', 'sort'});
    });

    test('search pages by offset and says whether there is more', () async {
      answer = (_) => _ok({'total': 3, 'items': [_json('a'), _json('b')]});
      final first = await repo.search(FilterState.defaults, '', limit: 2);
      expect(first.items.map((p) => p.id), ['a', 'b']);
      expect(first.hasMore, isTrue);
      expect(first.cursor, 2);
      expect(first.items.first.availability, AvailabilityStatus.fewLeft);
      answer = (_) => _ok({'total': 3, 'items': [_json('c')]});
      final second = await repo.search(FilterState.defaults, '', cursor: first.cursor, limit: 2);
      expect(requests.last.url.queryParameters['offset'], '2');
      expect(second.hasMore, isFalse);
      expect(second.cursor, isNull);
      expect(requests.last.headers['authorization'], 'Bearer t');
    });

    test('a search around a campus asks by position, not by each listing\'s own stored distance', () async {
      final campus = Catalog.selectableUniversities.firstWhere((u) => u != 'Cairo University, Giza' && Catalog.locationOf(u) != null);
      final at = Catalog.locationOf(campus)!;
      await repo.search(FilterState(university: 'Cairo University, Giza', distanceFrom: campus, sortBy: SortBy.distance), '');
      final q = requests.single.url.queryParameters;
      expect((q['lat'], q['lng'], q['sort']), ('${at.lat}', '${at.lng}', 'distance'));
      expect(q.containsKey('maxDistance'), isFalse);
      expect(fallback.calls, isEmpty);
    });

    test('nearest, candidates and comparable are asked of the API', () async {
      answer = (_) => _ok({'total': 0, 'items': []});
      await repo.nearest(limit: 3);
      expect(requests.last.url.queryParameters, {'sort': 'distance', 'limit': '3'});
      await repo.candidates(university: 'Cairo University, Giza', budget: 4000, slice: CandidateSlice.cheaper);
      expect(requests.last.url.queryParameters, {'university': 'Cairo University, Giza', 'maxRent': '4000', 'sort': 'price_asc', 'limit': '20'});
      await repo.candidates(university: 'Cairo University, Giza', budget: 4000, slice: CandidateSlice.elsewhere);
      expect(requests.last.url.queryParameters.containsKey('university'), isFalse);
      requests.clear();
      expect(await repo.candidates(university: 'x', budget: 0, slice: CandidateSlice.cheaper), isEmpty);
      expect(requests, isEmpty);
      answer = (_) => _ok({'total': 1, 'items': [_json('other')]});
      final found = await repo.comparable(Property.fromMap('me', {..._json('me'), 'area': 'Dokki'}));
      expect(found.map((p) => p.id), ['other']);
      expect(requests.first.url.queryParameters.keys, containsAll(['type', 'area']));
    });

    test('moderation pages, numbers and featuring go to the API', () async {
      answer = (_) => _ok({'total': 2, 'items': [_json('a')]});
      final page = await repo.moderationPage(limit: 1);
      expect((page.hasMore, page.cursor), (true, 1));
      expect(requests.last.url.path, '/v1/admin/listings');
      answer = (_) => _ok([{'day': 20261221, 'views': 2, 'saves': 1, 'requests': 0, 'accepted': 0}]);
      final days = await repo.dailyStats('p1', landlordId: 'l1', fromDay: '20261201');
      expect((days.single.day, days.single.views, days.single.saves), ('20261221', 2, 1));
      expect(requests.last.url.queryParameters['from'], '20261201');
      answer = (_) => _ok({'id': 'p1', 'featured': true});
      await repo.setFeatured('p1', true);
      expect(requests.last.url.path, '/v1/admin/listings/p1/featured');
    });

    test('an API failure reaches the screen as the failure it already shows', () async {
      answer = (_) => _err(429, 'resource-exhausted', 'Slow down a little.');
      await expectLater(repo.search(FilterState.defaults, ''), throwsA(isA<AppFailure>().having((f) => f.message, 'm', 'Slow down a little.')));
    });

    test('getById: found, gone (null), or an error', () async {
      answer = (_) => _ok(_json('p1', title: 'Found'));
      expect((await repo.getById('p1'))!.title, 'Found');
      expect(requests.last.url.path, '/v1/listings/p1');
      answer = (_) => _err(404, 'not-found', 'No such listing.');
      expect(await repo.getById('p1'), isNull);
      answer = (_) => _err(500, 'internal', 'x');
      await expectLater(repo.getById('p1'), throwsA(isA<AppFailure>()));
    });

    test('byIds keeps the order and skips the ones that are gone', () async {
      answer = (r) => r.url.path.endsWith('/b') ? _err(404, 'not-found', 'gone') : _ok(_json(r.url.pathSegments.last));
      expect((await repo.byIds(['c', 'b', 'a'])).map((p) => p.id), ['c', 'a']);
    });

    test('featured asks for featured ones, newest first', () async {
      answer = (_) => _ok({'total': 1, 'items': [_json('f')]});
      expect((await repo.featured(limit: 5)).single.id, 'f');
      expect(requests.last.url.queryParameters, {'featured': 'true', 'sort': 'newest', 'limit': '5'});
    });

    test('a new listing is posted with only the owner\'s fields; the id comes back', () async {
      answer = (_) => _ok({'id': 'new-1'}, 201);
      final id = await repo.save(Property.fromMap('', {...sampleListing().toMap(), 'landlordPhone': '+20 100 000 0000'}));
      expect(id, 'new-1');
      expect(requests.last.method, 'POST');
      final body = jsonDecode(requests.last.body) as Map;
      expect(body['landlordPhone'], '+20 100 000 0000');
      expect(body['availableBeds'], isNotNull);
      for (final server in ['featured', 'rating', 'reviewCount', 'views', 'favoritesCount', 'landlordId', 'landlordName', 'createdAt', 'keywords']) {
        expect(body.containsKey(server), isFalse, reason: server);
      }
    });

    test('an edit is a PATCH; keepBeds leaves the bed count to the server', () async {
      answer = (_) => _ok({'id': 'listing-1'});
      await repo.save(sampleListing(), keepBeds: true);
      expect(requests.last.method, 'PATCH');
      expect(requests.last.url.path, '/v1/listings/listing-1');
      final body = jsonDecode(requests.last.body) as Map;
      expect(body.containsKey('availableBeds'), isFalse);
      expect(body.containsKey('availability'), isFalse);
      await repo.save(sampleListing());
      expect((jsonDecode(requests.last.body) as Map).containsKey('availableBeds'), isTrue);
    });

    test('delete: done, or already gone is fine, other refusals are shown', () async {
      answer = (_) => _ok({'status': 'deleted'});
      await repo.delete(sampleListing());
      expect(requests.last.method, 'DELETE');
      answer = (_) => _err(404, 'not-found', 'gone');
      await repo.delete(sampleListing());
      answer = (_) => _err(403, 'permission-denied', 'Not your listing.');
      await expectLater(repo.delete(sampleListing()), throwsA(isA<AppFailure>()));
    });

    test('availability is an edit of two fields', () async {
      answer = (_) => _ok({'id': 'listing-1'});
      await repo.setAvailability('listing-1', AvailabilityStatus.fullyBooked, availableBeds: 0);
      expect(jsonDecode(requests.last.body), {'availability': 'Fully Booked', 'availableBeds': 0});
      await repo.setAvailability('listing-1', AvailabilityStatus.available,
          availableBeds: 2, availableFrom: () => '2027-02-01');
      expect(jsonDecode(requests.last.body), {'availability': 'Available', 'availableBeds': 2, 'availableFrom': '2027-02-01'});
      await repo.setAvailability('listing-1', AvailabilityStatus.available, availableFrom: () => null);
      expect(jsonDecode(requests.last.body), {'availability': 'Available', 'availableFrom': null});
    });

    test('the owner\'s pause is its own field, never the server\'s paused', () async {
      answer = (_) => _ok({'id': 'listing-1'});
      await repo.setPaused('listing-1', true);
      expect(requests.last.method, 'PATCH');
      expect(jsonDecode(requests.last.body), {'pausedByOwner': true});
    });

    test('the owner\'s phone: the number, none yet (403 is null), and a view that fails stays quiet', () async {
      answer = (_) => _ok({'phone': '+20 100'});
      expect(await repo.contactPhone('p'), '+20 100');
      answer = (_) => _err(403, 'permission-denied', 'later');
      expect(await repo.contactPhone('p'), isNull);
      answer = (_) => _err(500, 'internal', 'x');
      await repo.incrementViews('p', 'u');
      answer = (_) => _ok({'id': 'p'});
      await repo.saveContactPhone('p', '+20 111');
      expect(jsonDecode(requests.last.body), {'landlordPhone': '+20 111'});
    });

    test('live streams look again every few moments and stop when nobody listens', () async {
      var n = 0;
      answer = (_) => _ok([_json('mine-${++n}')]);
      final seen = <String>[];
      final sub = repo.watchByLandlord('l1').listen((l) => seen.add(l.single.id));
      await Future<void>.delayed(const Duration(milliseconds: 110));
      await sub.cancel();
      final count = seen.length;
      expect(count, greaterThanOrEqualTo(2));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(seen.length, count);
    });

    test('sample listings for development stay with Firestore', () async {
      await repo.seedSampleListings(const UserProfile(id: 'o', name: 'O', email: 'o@x.test', role: UserRole.landlord));
      expect(fallback.calls, ['seedSampleListings']);
      expect(requests, isEmpty);
    });
  });
}
