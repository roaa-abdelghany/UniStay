import 'package:cloud_functions/cloud_functions.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// Asks the `landlordEmail` Cloud Function.
class FunctionsLandlordContactRepository implements LandlordContactRepository {
  FunctionsLandlordContactRepository([FirebaseFunctions? functions]) : _injected = functions;
  final FirebaseFunctions? _injected;

  @override
  Future<String?> email(String propertyId) async {
    try {
      final functions = _injected ?? FirebaseFunctions.instance;
      final result = await functions
          .httpsCallable('landlordEmail', options: HttpsCallableOptions(timeout: const Duration(seconds: 12)))
          .call<Object?>({'propertyId': propertyId});
      return (result.data! as Map)['email'] as String? ?? '';
    } on FirebaseFunctionsException catch (e) {
      if (e.code == 'permission-denied') return null;
      rethrow;
    }
  }
}
