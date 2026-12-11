import 'package:cloud_functions/cloud_functions.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// Asks the `sendEmailCode` and `confirmEmailCode` Cloud Functions.
class FunctionsEmailCodeRepository implements EmailCodeRepository {
  /// [emulators] is whether this is an emulator build, the only one that keeps a test code the
  /// server answers with. [call] replaces the Cloud Functions call (tests).
  FunctionsEmailCodeRepository({
    FirebaseFunctions? functions,
    this.emulators = const bool.fromEnvironment('USE_EMULATORS'),
    Future<Object?> Function(String name, Map<String, Object?> data)? call,
  })  : _injected = functions,
        _callOverride = call;

  final FirebaseFunctions? _injected;
  final bool emulators;
  final Future<Object?> Function(String name, Map<String, Object?> data)? _callOverride;

  static const _unreachable = AppFailure(
    'No internet connection. Please try again.',
    code: FailureCodes.networkFailed,
  );
  static const _wrong = AppFailure('Something went wrong. Please try again.', code: FailureCodes.somethingWrong);

  @override
  Future<EmailCodeSend> send({required String language, bool fresh = false}) async {
    try {
      final data = await _call('sendEmailCode', {'language': language, 'fresh': fresh});
      return EmailCodeSend.fromMap(data, withTestCode: emulators) ?? (throw _wrong);
    } on FirebaseFunctionsException catch (e) {
      // The functions are not deployed: there are no codes, and the link is used instead.
      if (e.code == 'not-found' || e.code == 'unimplemented') {
        return const EmailCodeSend(EmailCodeSendStatus.unavailable);
      }
      throw _failure(e);
    }
  }

  @override
  Future<EmailCodeCheck> confirm(String code) async {
    try {
      final data = await _call('confirmEmailCode', {'code': code});
      return EmailCodeCheck.fromMap(data) ?? (throw _wrong);
    } on FirebaseFunctionsException catch (e) {
      throw _failure(e);
    }
  }

  Future<Map<String, dynamic>> _call(String name, Map<String, Object?> data) async {
    final Object? result;
    final override = _callOverride;
    if (override != null) {
      result = await override(name, data);
    } else {
      final functions = _injected ?? FirebaseFunctions.instance;
      result = (await functions
              .httpsCallable(name, options: HttpsCallableOptions(timeout: const Duration(seconds: 30)))
              .call<Object?>(data))
          .data;
    }
    if (result is! Map) throw _wrong;
    return Map<String, dynamic>.from(result);
  }

  /// The SDKs report a request that never arrived as one of these, `internal` among them.
  static AppFailure _failure(FirebaseFunctionsException e) =>
      const {'unavailable', 'deadline-exceeded', 'internal', 'unknown'}.contains(e.code) ? _unreachable : _wrong;
}
