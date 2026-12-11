import 'package:cloud_functions/cloud_functions.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// Asks the `walkingRoute` Cloud Function, once per listing and university while the app runs.
class FunctionsRouteRepository implements RouteRepository {
  FunctionsRouteRepository({
    FirebaseFunctions? functions,
    Future<Map<String, dynamic>> Function(Map<String, Object?> request)? ask,
  })  : _injected = functions,
        _ask = ask;

  final FirebaseFunctions? _injected;

  /// Stands in for the call in tests.
  final Future<Map<String, dynamic>> Function(Map<String, Object?> request)? _ask;

  /// What was answered, a "no way" included; a failed call is not remembered.
  final _found = <String, StreetRoute?>{};
  final _asking = <String, Future<StreetRoute?>>{};

  /// A listing whose pin moved is another question.
  static String _key(Property p, String university) => '${p.id}|$university|${p.lat}|${p.lng}';

  @override
  StreetRoute? known(Property property, String university) => _found[_key(property, university)];

  @override
  Future<StreetRoute?> walking(Property property, String university) {
    final key = _key(property, university);
    if (_found.containsKey(key)) return Future.value(_found[key]);
    return _asking[key] ??= _fetch(key, property.id, university).whenComplete(() {
      // A block: returning the removed future would make this wait for itself.
      _asking.remove(key);
    });
  }

  Future<StreetRoute?> _fetch(String key, String propertyId, String university) async {
    try {
      final request = <String, Object?>{'propertyId': propertyId, 'university': university};
      final answer = await (_ask ?? _call)(request);
      return _found[key] = StreetRoute.fromMap(answer);
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> _call(Map<String, Object?> request) async {
    final functions = _injected ?? FirebaseFunctions.instance;
    final result = await functions
        .httpsCallable('walkingRoute', options: HttpsCallableOptions(timeout: const Duration(seconds: 12)))
        .call<Object?>(request);
    return Map<String, dynamic>.from(result.data! as Map);
  }
}
