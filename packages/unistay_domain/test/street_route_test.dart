import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

void main() {
  // The example of the polyline format's description.
  const encoded = '_p~iF~ps|U_ulLnnqC_mqNvxq`@';

  test('an encoded line gives its positions', () {
    expect(decodePolyline(encoded), [
      (lat: 38.5, lng: -120.2),
      (lat: 40.7, lng: -120.95),
      (lat: 43.252, lng: -126.453),
    ]);
    expect(decodePolyline(''), isEmpty);
  });

  test('what is not a line is refused', () {
    for (final text in ['_p~iF', '_p~iF~ps|U_', 'not a line', '\u0001\u0001']) {
      expect(decodePolyline(text), isNull, reason: text);
    }
  });

  test('an answer with a way is a route, one without is none', () {
    final route = StreetRoute.fromMap({'points': encoded, 'meters': 1330})!;
    expect(route.points, hasLength(3));
    expect(route.km, 1.33);
    expect(StreetRoute.fromMap({'points': encoded, 'meters': 1392})!.km, 1.39);
    expect(StreetRoute.fromMap({'points': null, 'meters': null}), isNull);
    expect(StreetRoute.fromMap({'points': '_p~iF~ps|U', 'meters': 5}), isNull);
    expect(StreetRoute.fromMap({'points': encoded, 'meters': -1}), isNull);
  });

  test('walking a way along streets adds nothing for streets', () {
    expect(routeMinutes(1.33), 17);
    expect(routeMinutes(0.001), 1);
    expect(shownRouteMinutes(4.8), 60);
    expect(shownRouteMinutes(4.9), isNull);
  });
}
