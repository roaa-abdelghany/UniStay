import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

const _campus = 'Ain Shams University';

Property _listing({double lat = 30.07}) => Property.fromMap('p1', {'lat': lat, 'lng': 31.28});

void main() {
  const answer = {'points': '_p~iF~ps|U_ulLnnqC', 'meters': 900};

  test('a way is asked for once, and again when the pin moves', () async {
    final asked = <Map<String, Object?>>[];
    final routes = FunctionsRouteRepository(ask: (request) async {
      asked.add(request);
      return answer;
    });
    expect(routes.known(_listing(), _campus), isNull);

    final both = await Future.wait([routes.walking(_listing(), _campus), routes.walking(_listing(), _campus)]);
    expect(both.map((r) => r!.meters), [900, 900]);
    expect(routes.known(_listing(), _campus)!.meters, 900);
    await routes.walking(_listing(), _campus);
    expect(asked, [
      {'propertyId': 'p1', 'university': _campus}
    ]);

    await routes.walking(_listing(lat: 30.08), _campus);
    expect(asked, hasLength(2));
  });

  test('"no way" is remembered, a failed call is not', () async {
    var calls = 0;
    final none = FunctionsRouteRepository(ask: (_) async {
      calls++;
      return {'points': null, 'meters': null};
    });
    expect(await none.walking(_listing(), _campus), isNull);
    expect(await none.walking(_listing(), _campus), isNull);
    expect(calls, 1);

    final failing = FunctionsRouteRepository(ask: (_) async {
      calls++;
      throw StateError('offline');
    });
    expect(await failing.walking(_listing(), _campus), isNull);
    expect(await failing.walking(_listing(), _campus), isNull);
    expect(calls, 3);
  });
}
