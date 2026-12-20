import 'dart:convert';

import 'package:http/http.dart' as http;

/// One place found by a search: a short [name], a longer [label] (its address) and its position.
class PlaceSuggestion {
  const PlaceSuggestion({required this.name, required this.label, required this.lat, required this.lng});

  final String name;
  final String label;
  final double lat;
  final double lng;

  /// The address without the name it starts with, for the second line of a result.
  String get subtitle {
    final rest = label.startsWith(name) ? label.substring(name.length) : label;
    return rest.replaceFirst(RegExp(r'^[\s,،]+'), '');
  }
}

/// Looks places and addresses up for the map picker, with OpenStreetMap's Nominatim (free, no key). Its usage policy
/// asks for at most one request a second and for the app to identify itself: the picker waits 400 ms after the last
/// keystroke, and [userAgent] names the app. Every method returns an empty or null result on any failure, so the
/// landlord can still place the pin by hand.
///
/// Heavier use (many landlords at once) needs a geocoder of our own or a paid one: swap this class, nothing else
/// depends on Nominatim.
class PlacesService {
  PlacesService({http.Client? client, this.baseUrl = 'https://nominatim.openstreetmap.org'})
      : _client = client ?? http.Client(),
        _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;
  final String baseUrl;

  static const userAgent = 'UniStay/1.0 (student housing, Egypt)';
  static const _timeout = Duration(seconds: 8);

  void dispose() {
    if (_ownsClient) _client.close();
  }

  Map<String, String> get _headers => const {'User-Agent': userAgent, 'Accept-Language': 'en,ar'};

  /// Places matching [text] in Egypt, nearest to ([nearLat], [nearLng]) first when given.
  Future<List<PlaceSuggestion>> search(String text, {double? nearLat, double? nearLng}) async {
    final query = text.trim();
    if (query.length < 3) return const [];
    final params = <String, String>{
      'q': query,
      'format': 'jsonv2',
      'limit': '6',
      'countrycodes': 'eg',
      'addressdetails': '0',
      if (nearLat != null && nearLng != null)
        // A soft preference for the area around the campus: not a hard filter.
        'viewbox': '${nearLng - 0.5},${nearLat + 0.5},${nearLng + 0.5},${nearLat - 0.5}',
    };
    try {
      final res = await _client.get(Uri.parse('$baseUrl/search').replace(queryParameters: params), headers: _headers).timeout(_timeout);
      if (res.statusCode != 200) return const [];
      final list = jsonDecode(utf8.decode(res.bodyBytes));
      if (list is! List) return const [];
      return [
        for (final item in list)
          if (item is Map && _num(item['lat']) != null && _num(item['lon']) != null)
            PlaceSuggestion(
              name: (item['name'] as String?)?.trim().isNotEmpty == true
                  ? (item['name'] as String).trim()
                  : _firstPart((item['display_name'] as String?) ?? query),
              label: ((item['display_name'] as String?) ?? query).trim(),
              lat: _num(item['lat'])!,
              lng: _num(item['lon'])!,
            ),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// The address of a position, or null when none is found.
  Future<String?> addressOf(double lat, double lng) async {
    try {
      final uri = Uri.parse('$baseUrl/reverse').replace(
        queryParameters: {'lat': '$lat', 'lon': '$lng', 'format': 'jsonv2', 'zoom': '18'},
      );
      final res = await _client.get(uri, headers: _headers).timeout(_timeout);
      if (res.statusCode != 200) return null;
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      final name = body is Map ? body['display_name'] : null;
      return name is String && name.trim().isNotEmpty ? name.trim() : null;
    } catch (_) {
      return null;
    }
  }

  /// A position written in [text]: "30.02, 31.21", or a Google Maps link that holds one. A shortened link
  /// (maps.app.goo.gl) is followed once. Null when there is none.
  Future<({double lat, double lng})?> positionIn(String text) async {
    final direct = parsePosition(text);
    if (direct != null) return direct;
    final uri = Uri.tryParse(text.trim());
    if (uri == null || !(uri.scheme == 'https' || uri.scheme == 'http')) return null;
    const shortHosts = {'maps.app.goo.gl', 'goo.gl'};
    if (!shortHosts.contains(uri.host)) return null;
    try {
      final request = http.Request('GET', uri)..followRedirects = false;
      final res = await _client.send(request).timeout(_timeout);
      final next = res.headers['location'];
      await res.stream.drain<void>();
      return next == null ? null : parsePosition(next);
    } catch (_) {
      return null;
    }
  }

  /// The position inside [text], without any network call. Understands "lat, lng", `@lat,lng`, `!3dLAT!4dLNG`,
  /// and the `q`, `ll` and `query` parameters of a map link. Positions outside the globe are refused.
  static ({double lat, double lng})? parsePosition(String text) {
    final s = Uri.decodeFull(text.trim());
    final patterns = [
      RegExp(r'!3d(-?\d+(?:\.\d+)?)!4d(-?\d+(?:\.\d+)?)'),
      RegExp(r'@(-?\d+(?:\.\d+)?),\s*(-?\d+(?:\.\d+)?)'),
      RegExp(r'[?&](?:q|ll|query|destination)=(-?\d+(?:\.\d+)?)[, +]+(-?\d+(?:\.\d+)?)'),
      RegExp(r'^(-?\d+(?:\.\d+)?)\s*[,;\s]\s*(-?\d+(?:\.\d+)?)$'),
    ];
    for (final pattern in patterns) {
      final m = pattern.firstMatch(s);
      if (m == null) continue;
      final lat = double.parse(m.group(1)!);
      final lng = double.parse(m.group(2)!);
      if (lat.abs() <= 90 && lng.abs() <= 180) return (lat: lat, lng: lng);
    }
    return null;
  }

  static double? _num(Object? v) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) : null);

  static String _firstPart(String s) => s.split(',').first.trim();
}
