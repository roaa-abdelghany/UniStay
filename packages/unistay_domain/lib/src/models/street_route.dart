import '../logic/geo.dart';
import 'property.dart';

/// The walking way along streets from a university to a listing.
class StreetRoute {
  const StreetRoute({required this.points, required this.meters});

  /// The way, from the university's end, as latitudes and longitudes in degrees; at least two.
  final List<LatLngPoint> points;

  /// Its length along the streets.
  final int meters;

  /// In km, to ten metres, as distances are shown.
  double get km => (meters / 10).round() / 100;

  /// From what the `walkingRoute` function answers, or null when that holds no way to draw.
  static StreetRoute? fromMap(Map<String, dynamic> map) {
    final encoded = map['points'];
    final meters = map['meters'];
    if (encoded is! String || meters is! num || meters < 0) return null;
    final points = decodePolyline(encoded);
    return points == null || points.length < 2 ? null : StreetRoute(points: points, meters: meters.round());
  }
}

/// Finds walking routes.
abstract class RouteRepository {
  /// The way already found for [property] from [university], if any, without waiting.
  StreetRoute? known(Property property, String university);

  /// The way from [university] to [property], or null when none can be drawn or found just now.
  /// Never throws.
  Future<StreetRoute?> walking(Property property, String university);
}
