import 'package:cloud_functions/cloud_functions.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// Asks the `assistantChat` Cloud Function.
class FunctionsAssistantRepository implements AssistantRepository {
  FunctionsAssistantRepository([FirebaseFunctions? functions]) : _injected = functions;
  final FirebaseFunctions? _injected;

  @override
  Future<AssistantReply> ask(String message, {required String language}) async {
    try {
      final functions = _injected ?? FirebaseFunctions.instance;
      final result = await functions
          .httpsCallable('assistantChat', options: HttpsCallableOptions(timeout: const Duration(seconds: 20)))
          .call<Object?>({'message': message, 'language': language});
      final data = result.data;
      if (data is! Map) throw const AppFailure('The assistant sent no answer.', code: FailureCodes.assistantFailed);
      return AssistantReply.fromMap(Map<String, dynamic>.from(data));
    } on FirebaseFunctionsException catch (e) {
      if (e.code == 'resource-exhausted') {
        final details = e.details;
        if (details is Map && details['daily'] == true) {
          throw const AppFailure('You have reached the limit of assistant messages for today. Try again tomorrow.',
              code: FailureCodes.assistantDailyLimit);
        }
        throw const AppFailure('Too many messages. Try again in a few minutes.', code: FailureCodes.assistantBusy);
      }
      throw const AppFailure('The assistant is not available right now.', code: FailureCodes.assistantFailed);
    }
  }
}
