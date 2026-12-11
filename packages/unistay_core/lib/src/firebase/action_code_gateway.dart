import 'package:firebase_auth/firebase_auth.dart';

/// What `checkActionCode` reports about a code: the account email and, for an email change, the previous one.
class ActionCodeDetails {
  const ActionCodeDetails({this.email, this.previousEmail});

  final String? email;
  final String? previousEmail;
}

/// A failed step of the email action page. [code] is one of the constants below.
class ActionCodeFailure implements Exception {
  const ActionCodeFailure(this.code);

  static const invalidCode = 'invalid-code';
  static const wrongPassword = 'wrong-password';
  static const weakPassword = 'weak-password';
  static const tooManyAttempts = 'too-many-attempts';
  static const network = 'network';
  static const failed = 'failed';

  final String code;

  @override
  String toString() => 'ActionCodeFailure($code)';
}

/// The Firebase Auth calls behind the email action page. Tests use a hand-written fake.
abstract class ActionCodeGateway {
  /// Reads the code without applying it.
  Future<ActionCodeDetails> checkCode(String oobCode);

  /// Reads a password reset code and returns the account email. Does not apply it.
  Future<String> verifyResetCode(String oobCode);

  /// Applies a verification or email-change code.
  Future<void> applyCode(String oobCode);

  Future<void> confirmPasswordReset(String oobCode, String newPassword);

  /// Signs in with the account's own password. Throws [ActionCodeFailure.wrongPassword] when it does not match.
  Future<void> signInWithPassword(String email, String password);

  /// Brings the signed-in user and its token up to date, so the app sees the verified email.
  Future<void> reloadCurrentUser();

  Future<void> sendPasswordReset(String email);

  /// The provider ids the signed-in account has besides its password, such as 'google.com'.
  Future<List<String>> otherSignInProviders();

  /// Removes the given sign-in providers from the signed-in account.
  Future<void> unlinkProviders(List<String> providerIds);
}

/// [ActionCodeGateway] over [FirebaseAuth].
class FirebaseActionCodeGateway implements ActionCodeGateway {
  FirebaseActionCodeGateway([FirebaseAuth? auth]) : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;

  @override
  Future<ActionCodeDetails> checkCode(String oobCode) => _guard(() async {
        final info = await _auth.checkActionCode(oobCode);
        final email = info.data['email'];
        final previous = info.data['previousEmail'];
        return ActionCodeDetails(
          email: email is String && email.isNotEmpty ? email : null,
          previousEmail: previous is String ? previous : null,
        );
      });

  @override
  Future<String> verifyResetCode(String oobCode) => _guard(() => _auth.verifyPasswordResetCode(oobCode));

  @override
  Future<void> applyCode(String oobCode) => _guard(() => _auth.applyActionCode(oobCode));

  @override
  Future<void> confirmPasswordReset(String oobCode, String newPassword) =>
      _guard(() => _auth.confirmPasswordReset(code: oobCode, newPassword: newPassword));

  @override
  Future<void> signInWithPassword(String email, String password) => _guard(() async {
        try {
          await _auth.signInWithEmailAndPassword(email: email, password: password);
        } on FirebaseAuthException catch (e) {
          if (e.code == 'wrong-password' || e.code == 'invalid-credential' || e.code == 'user-not-found') {
            throw const ActionCodeFailure(ActionCodeFailure.wrongPassword);
          }
          rethrow;
        }
      });

  @override
  Future<void> reloadCurrentUser() => _guard(() async {
        await _auth.currentUser?.reload();
        await _auth.currentUser?.getIdToken(true);
      });

  @override
  Future<void> sendPasswordReset(String email) => _guard(() async {
        try {
          await _auth.sendPasswordResetEmail(email: email);
        } on FirebaseAuthException catch (e) {
          // Same as the sign-in screen: never reveal whether an account exists.
          if (e.code != 'user-not-found') rethrow;
        }
      });

  @override
  Future<List<String>> otherSignInProviders() async {
    final providers = _auth.currentUser?.providerData ?? const <UserInfo>[];
    return [for (final info in providers) info.providerId].where((id) => id != 'password').toList();
  }

  @override
  Future<void> unlinkProviders(List<String> providerIds) => _guard(() async {
        for (final id in providerIds) {
          await _auth.currentUser?.unlink(id);
        }
      });

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on ActionCodeFailure {
      rethrow;
    } on FirebaseAuthException catch (e) {
      throw ActionCodeFailure(_codeFor(e.code));
    } catch (_) {
      throw const ActionCodeFailure(ActionCodeFailure.failed);
    }
  }

  static String _codeFor(String code) => switch (code) {
        'expired-action-code' || 'invalid-action-code' => ActionCodeFailure.invalidCode,
        'weak-password' => ActionCodeFailure.weakPassword,
        'too-many-requests' => ActionCodeFailure.tooManyAttempts,
        'network-request-failed' => ActionCodeFailure.network,
        _ => ActionCodeFailure.failed,
      };
}
