import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../services/session_cache.dart';
import 'collections.dart';

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? db,
    GoogleSignIn? google,
    SessionCache? cache,
    bool linkOnSignUp = true,
    Future<Future<void> Function()> Function()? beforeDelete,
    Future<UserProfile?> Function(String uid)? profileReader,
    Future<void> Function(UserProfile profile)? profileWriter,
  }) : this._(auth ?? FirebaseAuth.instance, db ?? FirebaseFirestore.instance, google, cache, linkOnSignUp,
            beforeDelete, profileReader, profileWriter);

  FirebaseAuthRepository._(
      this._auth,
      this._db,
      this._googleOverride,
      SessionCache? cache,
      this.linkOnSignUp,
      this.beforeDelete,
      this.profileReader,
      this.profileWriter)
      : _cache = cache ?? SessionCache.firestore(_db);

  /// Whether sign up emails Firebase's built-in verification link.
  final bool linkOnSignUp;

  /// Run before an account is deleted; what it returns is run once it is gone (the API's copy of the data).
  final Future<Future<void> Function()> Function()? beforeDelete;

  /// Optional account backend. When provided, sign-up/sign-in do not read or write Firestore profiles.
  final Future<UserProfile?> Function(String uid)? profileReader;
  final Future<void> Function(UserProfile profile)? profileWriter;

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final GoogleSignIn? _googleOverride;

  /// Keeps the database's cache to the signed-in account. Everything that signs in waits for it
  /// before reading.
  final SessionCache _cache;

  Future<void> _syncCache() => _cache.sync(() => _auth.currentUser?.uid);

  GoogleSignIn? _googleInstance;

  /// Created on first use: building GoogleSignIn on web throws at startup (no web client id),
  /// and web signs in with a popup instead.
  GoogleSignIn get _google => _googleOverride ?? (_googleInstance ??= GoogleSignIn());

  /// The sessions in order. A signed-in account is passed on only once the cache holds nothing of
  /// another one; a signed-out state at once (the screens then stop listening), and the cache is
  /// cleared after it.
  @override
  Stream<String?> authStateChanges() {
    late final StreamController<String?> out;
    StreamSubscription<User?>? source;
    var passedOn = Future<void>.value();
    out = StreamController<String?>(
      onListen: () => source = _auth.authStateChanges().listen(
        (user) {
          final cleared = _syncCache();
          passedOn = passedOn.then((_) async {
            if (user != null) await cleared;
            if (!out.isClosed) out.add(user?.uid);
          });
        },
        onError: out.addError,
        onDone: () => passedOn.then((_) => out.close()),
      ),
      onCancel: () => source?.cancel(),
    );
    return out.stream;
  }

  @override
  Future<bool> hasUnsentChanges() async =>
      _auth.currentUser != null && !await _cache.flush(const Duration(seconds: 3));

  @override
  String? get currentUserId => _auth.currentUser?.uid;

  @override
  String? get currentEmail => _auth.currentUser?.email;

  @override
  bool get isEmailVerified => _auth.currentUser?.emailVerified ?? false;

  @override
  Future<void> sendEmailVerification() => _guard(() async {
        final user = _auth.currentUser;
        if (user == null) throw const AppFailure('You are not signed in.', code: FailureCodes.notSignedIn);
        await user.sendEmailVerification();
      });

  @override
  Future<bool> reloadEmailVerification() => _guard(() async {
        final user = _auth.currentUser;
        if (user == null) return false;
        await user.reload();
        // A forced refresh makes the email_verified claim in the rules' token current.
        await _auth.currentUser?.getIdToken(true);
        return _auth.currentUser?.emailVerified ?? false;
      });

  @override
  Future<UserProfile> signUp({
    required String name,
    required String email,
    required String password,
    required UserRole role,
    required String university,
    String language = 'en',
    int budget = UserProfile.noBudget,
  }) =>
      _guard(() async {
        final cleanName = _cleanName(name, '');
        if (cleanName.isEmpty) throw const AppFailure('Please enter your name.', code: FailureCodes.nameRequired);
        final cleanEmail = email.trim().toLowerCase();
        await _syncCache();
        final cred = await _auth.createUserWithEmailAndPassword(
          email: cleanEmail,
          password: password,
        );
        final user = cred.user!;
        await _syncCache();
        final profile = UserProfile(
          id: user.uid,
          name: cleanName,
          email: cleanEmail,
          role: role,
          university: university,
          budget: budget,
          language: language,
        );
        try {
          await user.updateDisplayName(cleanName);
          if (profileWriter == null) await _createProfile(profile);
        } catch (_) {
          // Do not leave an account without a profile, or the email can never sign up again.
          _cache.release(user.uid);
          try {
            await user.delete();
          } catch (_) {}
          rethrow;
        }
        try {
          await profileWriter?.call(profile);
        } catch (_) {
          _cache.release(user.uid);
          await signOut();
          rethrow;
        }
        // Best-effort: the account works without the email, and the banner offers a resend.
        if (linkOnSignUp) {
          try {
            await user.sendEmailVerification();
          } catch (_) {}
        }
        return profile;
      });

  @override
  Future<UserProfile> signIn({
    required String email,
    required String password,
    UserRole? role,
  }) =>
      _guard(() async {
        await _syncCache();
        final cred = await _auth.signInWithEmailAndPassword(
          email: email.trim().toLowerCase(),
          password: password,
        );
        final user = cred.user!;
        await _syncCache();
        if (profileReader != null) {
          final UserProfile? profile;
          try {
            profile = await profileReader!(user.uid);
          } catch (_) {
            _cache.release(user.uid);
            await signOut();
            rethrow;
          }
          if (profile == null) {
            _cache.release(user.uid);
            await signOut();
            throw const AppFailure('This account has not been registered with UniStay yet.',
                code: FailureCodes.somethingWrong);
          }
          if (role != null) await _ensureRole(profile, role);
          return profile;
        }
        final snap = await _db.users.doc(user.uid).get();
        if (!snap.exists) {
          // Account exists in Auth but has no profile yet (e.g. created in the console).
          // A stored role wins: the rules refuse a profile whose role differs from roles/{uid}.
          final profile = UserProfile(
            id: user.uid,
            name: _cleanName(user.displayName ?? email.split('@').first, 'UniStay User'),
            email: user.email ?? email,
            role: await _storedRole(user.uid) ?? role ?? UserRole.student,
          );
          await _createProfile(profile);
          return profile;
        }
        final profile = UserProfile.fromMap(user.uid, snap.data()!);
        if (role != null) await _ensureRole(profile, role);
        return profile;
      });

  @override
  Future<UserProfile> signInWithGoogle({
    required UserRole role,
    required String university,
    bool enforceRole = true,
    String language = 'en',
    Future<UserRole?> Function(UserRole? role)? confirmNewAccount,
    int? Function()? budget,
  }) =>
      _guard(() async {
        UserCredential cred;
        if (kIsWeb) {
          // Nothing is awaited first: a browser blocks a popup that does not follow the click.
          cred = await _auth.signInWithPopup(GoogleAuthProvider());
        } else {
          await _syncCache();
          final account = await _google.signIn();
          if (account == null) throw const AppFailure('Google sign-in was cancelled.', code: FailureCodes.googleCancelled);
          final tokens = await account.authentication;
          cred = await _auth.signInWithCredential(GoogleAuthProvider.credential(
            accessToken: tokens.accessToken,
            idToken: tokens.idToken,
          ));
        }
        final user = cred.user!;
        await _syncCache();
        final UserProfile? storedProfile;
        if (profileReader == null) {
          final snap = await _db.users.doc(user.uid).get();
          storedProfile = snap.exists ? UserProfile.fromMap(user.uid, snap.data()!) : null;
        } else {
          try {
            storedProfile = await profileReader!(user.uid);
          } catch (_) {
            _cache.release(user.uid);
            await signOut();
            rethrow;
          }
        }
        if (storedProfile != null) {
          final profile = storedProfile;
          if (enforceRole) await _ensureRole(profile, role);
          return profile;
        }
        // As in signIn: a stored role wins, since the rules refuse a profile whose role differs.
        var newRole = profileReader == null ? await _storedRole(user.uid) ?? (enforceRole ? role : null) : (enforceRole ? role : null);
        // An account of the other role is refused before it is asked anything.
        if (enforceRole && newRole != role) await _refuseRole(user.uid, newRole!);
        if (confirmNewAccount != null) {
          final answer = await confirmNewAccount(newRole);
          if (answer == null) {
            await _abandonSignIn(cred);
            throw const AppFailure('Google sign-in was cancelled.', code: FailureCodes.googleCancelled);
          }
          newRole ??= answer;
        }
        final profile = UserProfile(
          id: user.uid,
          name: _cleanName(user.displayName, 'UniStay User'),
          email: (user.email ?? '').toLowerCase(),
          phone: user.phoneNumber ?? '',
          role: newRole ?? role,
          university: university,
          avatarUrl: user.photoURL,
          budget: budget?.call() ?? UserProfile.noBudget,
          language: language,
        );
        if (profileWriter == null) {
          await _createProfile(profile);
        } else {
          await profileWriter!(profile);
        }
        return profile;
      });

  @override
  Future<void> changePassword(String newPassword) => _guard(() async {
        final user = _auth.currentUser;
        if (user == null) throw const AppFailure('You are not signed in.', code: FailureCodes.notSignedIn);
        await user.updatePassword(newPassword);
        // The change ends earlier sign-ins, for push this one too. Sign in again with the new
        // password so that this device can stay registered.
        final email = user.email;
        if (email == null) return;
        try {
          await user.reauthenticateWithCredential(
              EmailAuthProvider.credential(email: email, password: newPassword));
          await user.getIdToken(true);
        } catch (_) {
          // The password is changed either way; push resumes at the next sign-in.
        }
      });

  @override
  Future<void> sendPasswordReset(String email) => _guard(() async {
        try {
          await _auth.sendPasswordResetEmail(email: email.trim().toLowerCase());
        } on FirebaseAuthException catch (e) {
          // Do not reveal whether an account exists for this address.
          if (e.code != 'user-not-found') rethrow;
        }
      });

  @override
  Future<void> signInWithoutProfile({required String email, required String password}) =>
      _guard(() async {
        await _syncCache();
        await _auth.signInWithEmailAndPassword(
          email: email.trim().toLowerCase(),
          password: password,
        );
      });

  /// The cache is cleared right after, without holding up the screens; the next sign-in waits for
  /// it. (A web page starts afresh instead.)
  @override
  Future<void> signOut() async {
    await _signOutOfGoogle();
    await _auth.signOut();
    unawaited(_syncCache());
  }

  /// So that the next Google sign-in asks which account. Web signs in with a popup instead, which
  /// leaves nothing to sign out of.
  Future<void> _signOutOfGoogle() async {
    if (kIsWeb) return;
    try {
      await _google.signOut();
    } catch (_) {}
  }

  /// Deletes the login, and nothing else: the server removes everything of the account once the
  /// login is gone (functions/lib/erase.js), so a deletion cannot be left half done by this device.
  @override
  Future<void> deleteAccount() => _guard(() async {
        final user = _auth.currentUser;
        if (user == null) return;
        // Asked for first: Firebase refuses to delete a login that signed in too long ago.
        final signedInAt = user.metadata.lastSignInTime;
        if (signedInAt == null || DateTime.now().difference(signedInAt) > const Duration(minutes: 5)) {
          throw const AppFailure('For security, please log out and sign in again, then retry.', code: FailureCodes.reauthRequired);
        }
        final after = await beforeDelete?.call();
        await user.delete();
        await after?.call();
        await _signOutOfGoogle();
        unawaited(_syncCache());
      });

  /// Signs out of a sign-in that gets no profile. An account this sign-in has just
  /// created is removed too (best-effort), or its email could never sign up with a password.
  Future<void> _abandonSignIn(UserCredential cred) async {
    final uid = cred.user?.uid;
    if (uid != null) _cache.release(uid);
    if (cred.additionalUserInfo?.isNewUser ?? false) {
      try {
        await cred.user!.delete();
      } catch (_) {}
    }
    await signOut();
  }

  /// Role stored in roles/{uid}, or `null` when the account has none yet.
  Future<UserRole?> _storedRole(String uid) async {
    final value = (await _db.roles.doc(uid).get()).data()?['role'];
    return value is String ? UserRole.fromValue(value) : null;
  }

  /// Writes the profile and, when roles/{uid} does not exist yet, that doc too, in one batch.
  /// The rules require the two to agree, so a re-created profile cannot change its role.
  Future<void> _createProfile(UserProfile profile) async {
    final rolesRef = _db.roles.doc(profile.id);
    final batch = _db.batch()..set(_db.users.doc(profile.id), profile.toMap());
    if (!(await rolesRef.get()).exists) {
      batch.set(rolesRef, {'role': profile.role.value});
    }
    await batch.commit();
  }

  Future<void> _ensureRole(UserProfile profile, UserRole expected) async {
    if (profile.role != expected) await _refuseRole(profile.id, profile.role);
  }

  /// Signs out the account [uid], whose [role] this app does not serve, and says which app does.
  Future<Never> _refuseRole(String uid, UserRole role) async {
    _cache.release(uid);
    await signOut();
    throw role == UserRole.landlord
        ? const AppFailure(
            'This account is registered as a landlord. Please use the UniStay Landlord app.',
            code: FailureCodes.landlordAccountOnly,
          )
        : const AppFailure(
            'This account is registered as a student. Please use the UniStay Student app.',
            code: FailureCodes.studentAccountOnly,
          );
  }

  /// Trimmed and capped at 100 characters (the rules' name limit); [fallback] when blank.
  static String _cleanName(String? raw, String fallback) {
    final runes = (raw ?? '').trim().runes;
    if (runes.isEmpty) return fallback;
    return String.fromCharCodes(runes.take(100));
  }

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on AppFailure {
      rethrow;
    } on FirebaseAuthException catch (e) {
      throw _authFailure(e);
    } on FirebaseException catch (e) {
      throw e.message == null
          ? const AppFailure('Something went wrong. Please try again.', code: FailureCodes.somethingWrong)
          : AppFailure(e.message!);
    }
  }

  /// The failure for a Firebase Auth error: a coded, translatable message for the known codes.
  static AppFailure _authFailure(FirebaseAuthException e) {
    AppFailure coded(String message, String code) => AppFailure(message, code: code);
    switch (e.code) {
      case 'invalid-email':
        return coded('Please enter a valid email address.', FailureCodes.invalidEmail);
      case 'user-disabled':
        return coded('This account has been disabled.', FailureCodes.userDisabled);
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return coded('Incorrect email or password.', FailureCodes.invalidCredential);
      case 'email-already-in-use':
        return coded('An account already exists with this email. Try signing in.', FailureCodes.emailInUse);
      case 'weak-password':
        return coded('Password must be at least 6 characters.', FailureCodes.weakPassword);
      case 'requires-recent-login':
        return coded(
            'For security, please log out and sign in again, then retry.', FailureCodes.reauthRequired);
      case 'network-request-failed':
        return coded('No internet connection. Please try again.', FailureCodes.networkFailed);
      case 'configuration-not-found':
      case 'operation-not-allowed':
        return coded(
            'Sign-up is not enabled for this app yet. In the Firebase console, open '
            'Authentication and enable the Email/Password and Google providers.',
            FailureCodes.signUpDisabled);
      case 'too-many-requests':
        return coded('Too many attempts. Please wait a moment and try again.', FailureCodes.tooManyAttempts);
      default:
        final message = e.message;
        return message == null
            ? coded('Authentication failed. Please try again.', FailureCodes.authFailed)
            : AppFailure(message);
    }
  }
}
