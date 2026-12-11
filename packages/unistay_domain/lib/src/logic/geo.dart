import 'dart:math' as math;

const double _earthRadiusKm = 6371.0;

/// The walking time shown with a distance is an estimate, always worded "about". It assumes a walk
/// at [walkingKmPerHour] along streets that make the way [walkingDetourFactor] times the straight
/// line the distances are measured on. Roads, crossings and bridges are not looked at.
/// `functions/lib/campus.js` uses the same two figures: change both together
/// (`test/fixtures/search_cases.json` is checked on both sides).
const double walkingKmPerHour = 4.8;
const double walkingDetourFactor = 1.3;

/// About how many minutes it takes to walk to a place [km] away in a straight line; at least 1.
int walkingMinutes(double km) => math.max(1, (km * walkingDetourFactor / walkingKmPerHour * 60).round());

/// The longest walk a time is shown for; farther than this the distance is shown alone.
const int walkingShownMaxMinutes = 60;

/// [walkingMinutes] to show beside a distance, or null when that is too far to walk. The search by
/// walking time is not limited by this: it uses [walkingMinutes].
int? shownWalkingMinutes(double km) {
  final minutes = walkingMinutes(km);
  return minutes <= walkingShownMaxMinutes ? minutes : null;
}

/// A position, in degrees.
typedef LatLngPoint = ({double lat, double lng});

/// About how many minutes it takes to walk a way of [km] along streets; at least 1. Unlike
/// [walkingMinutes], nothing is added for streets: [km] already follows them.
int routeMinutes(double km) => math.max(1, (km / walkingKmPerHour * 60).round());

/// [routeMinutes] to show, or null when that is too far to walk.
int? shownRouteMinutes(double km) {
  final minutes = routeMinutes(km);
  return minutes <= walkingShownMaxMinutes ? minutes : null;
}

/// The positions of an encoded polyline (precision 5, as routing services send it), or null when
/// [encoded] is not one.
List<LatLngPoint>? decodePolyline(String encoded) {
  final points = <LatLngPoint>[];
  var at = 0, lat = 0, lng = 0;
  int? next() {
    var shift = 0, value = 0;
    while (at < encoded.length && shift <= 30) {
      final chunk = encoded.codeUnitAt(at++) - 63;
      if (chunk < 0 || chunk > 63) return null;
      value |= (chunk & 0x1f) << shift;
      // The sign is in the lowest bit. Written without `~`, which the web computes unsigned.
      if (chunk < 0x20) return value.isOdd ? -(value >> 1) - 1 : value >> 1;
      shift += 5;
    }
    return null;
  }

  while (at < encoded.length) {
    final dLat = next();
    final dLng = dLat == null ? null : next();
    if (dLat == null || dLng == null) return null;
    lat += dLat;
    lng += dLng;
    final point = (lat: lat / 1e5, lng: lng / 1e5);
    if (point.lat.abs() > 90 || point.lng.abs() > 180) return null;
    points.add(point);
  }
  return points;
}

/// The straight-line distance in km that about [minutes] of walking covers.
double kmWithinWalk(num minutes) => minutes / 60 * walkingKmPerHour / walkingDetourFactor;

/// A latitude span, in degrees, that holds every point within [km] of a given one. A degree of
/// latitude is about 111.2 km; 111 errs on the wide side.
double latitudeDegreesFor(double km) => km / 111.0;

/// Great-circle distance in kilometres between two WGS84 points (degrees).
double haversineKm(double lat1, double lng1, double lat2, double lng2) {
  double rad(double degrees) => degrees * math.pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.sin(dLng / 2) * math.sin(dLng / 2);
  return 2 * _earthRadiusKm * math.asin(math.min(1.0, math.sqrt(a)));
}
