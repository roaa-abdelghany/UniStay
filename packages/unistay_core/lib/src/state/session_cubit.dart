import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../services/local_store.dart';
import '../services/push_service.dart';

enum SessionStatus { unknown, unauthenticated, authenticated }

class SessionState {
  const SessionState._(this.status, this.profile, [this.emailStep = false]);
  const SessionState.unknown() : this._(SessionStatus.unknown, null);
  const SessionState.unauthenticated() : this._(SessionStatus.unauthenticated, null);
  const SessionState.authenticated(UserProfile profile, {bool emailStep = false})
      : this._(SessionStatus.authenticated, profile, emailStep);

  final SessionStatus status;
  final UserProfile? profile;

  /// The account has just signed up and is to be shown the email verification step before the app
  /// (see [SessionCubit.expectEmailStep]).
  final bool emailStep;

  bool get isAuthenticated => status == SessionStatus.authenticated;
}

/// Tracks Firebase auth and keeps the signed-in user's profile live.
///
/// A single-role app passes its [requiredRole]; an account of the other role
/// is signed out so a landlord can't end up inside the student app and vice
/// versa. The combined app passes null and accepts both roles.
class SessionCubit extends Cubit<SessionState> {
  SessionCubit({
    required AuthRepository auth,
    required UserRepository users,
    this.requiredRole,
    this.profileTimeout = const Duration(seconds: 10),
    PushGateway? push,
    LocalStore? local,
  })  : _auth = auth,
        _users = users,
        _push = push,
        _local = local,
        super(const SessionState.unknown()) {
    _authSub = _auth.authStateChanges().listen(_onAuthChanged);
  }

  final AuthRepository _auth;
  final UserRepository _users;
  final PushGateway? _push;
  final LocalStore? _local;
  final UserRole? requiredRole;

  /// The signed-in account, whose data on this device is in use.
  String? _localUid;

  /// Last push decision made for a profile (`uid|enabled|verified`), so only real changes call
  /// the gateway.
  String? _pushKey;

  /// How long a signed-in account may lack a profile document before it is signed out.
  final Duration profileTimeout;

  StreamSubscription<String?>? _authSub;
  StreamSubscription<UserProfile?>? _profileSub;
  Timer? _missingProfileTimer;

  /// Whether the signed-in account's profile document was last seen missing.
  bool _profileMissing = false;

  /// How many [holdProfileTimeout] calls are running.
  int _timeoutHolds = 0;

  UserProfile? get profile => state.profile;

  bool _emailStep = false;

  SessionState _signedIn(UserProfile p) =>
      SessionState.authenticated(p, emailStep: _emailStep && !_auth.isEmailVerified);

  /// Call before signing up with a password: the new session then begins with the email
  /// verification step.
  void expectEmailStep() => _emailStep = true;

  /// The email verification step is done with (verified, put off, or the sign up failed).
  void finishEmailStep() {
    if (!_emailStep) return;
    _emailStep = false;
    final p = state.profile;
    if (p != null && !isClosed) emit(_signedIn(p));
  }

  /// Call after the account's email has just been verified. That changes neither the signed-in user
  /// nor the profile, so the screens are told here, and this device is registered for push.
  void emailVerified() {
    _emailStep = false;
    final p = state.profile;
    if (p == null || isClosed) return;
    emit(_signedIn(p));
    _syncPush(p);
  }

  void _onAuthChanged(String? uid) {
    _profileSub?.cancel();
    _cancelMissingProfileTimer();
    _profileMissing = false;
    _syncLocal(uid);
    if (uid == null) {
      _pushKey = null;
      _emailStep = false;
      // However the session ended, this device's token must stop working.
      final push = _push;
      if (push != null) unawaited(push.invalidate());
      emit(const SessionState.unauthenticated());
      return;
    }
    // A brand-new account has no profile document for a moment after sign-up,
    // so `null` keeps us in `unknown` (loading) until it arrives. If it never
    // arrives, sign out instead of loading forever.
    _profileSub = _users.watchProfile(uid).listen((p) {
      _profileMissing = p == null;
      if (p == null) {
        _startMissingProfileTimer();
        return;
      }
      _cancelMissingProfileTimer();
      if (requiredRole != null && p.role != requiredRole) {
        _auth.signOut();
        return;
      }
      emit(_signedIn(p));
      _syncPush(p);
    }, onError: (_) {
      _cancelMissingProfileTimer();
      _auth.signOut();
      emit(const SessionState.unauthenticated());
    });
  }

  /// What this device remembers for an account goes with its session, however that ended (sign out,
  /// account deletion, or the server ending it).
  void _syncLocal(String? uid) {
    final previous = _localUid;
    _localUid = uid;
    final local = _local;
    if (local == null) return;
    if (previous != null && previous != uid) unawaited(local.clear(previous));
    if (uid != null) {
      unawaited(local.open(uid));
    } else if (previous == null) {
      // A session that ended while the app was closed.
      unawaited(local.clearAll());
    }
  }

  void _startMissingProfileTimer() {
    if (_timeoutHolds > 0 || isClosed) return;
    _missingProfileTimer ??= Timer(profileTimeout, () {
      _missingProfileTimer = null;
      _auth.signOut();
    });
  }

  void _cancelMissingProfileTimer() {
    _missingProfileTimer?.cancel();
    _missingProfileTimer = null;
  }

  /// Runs [body] without the missing-profile timeout: a new account has no profile
  /// while its owner is still accepting the terms (and choosing the role). The
  /// timeout starts afresh afterwards if the profile is still missing.
  Future<T> holdProfileTimeout<T>(Future<T> Function() body) async {
    _timeoutHolds++;
    _cancelMissingProfileTimer();
    try {
      return await body();
    } finally {
      _timeoutHolds--;
      if (_profileMissing) _startMissingProfileTimer();
    }
  }

  /// Saves profile changes, updating the UI immediately.
  Future<void> updateProfile(UserProfile updated) async {
    emit(_signedIn(updated));
    _syncPush(updated);
    await _users.saveProfile(updated);
  }

  /// Call after the account's email has just been verified: that changes neither the signed-in
  /// user nor the profile, so nothing else would register this device.
  void refreshPush() {
    final p = state.profile;
    if (p != null) _syncPush(p);
  }

  /// Enables push when the profile wants it and the email is verified (the rules accept no
  /// device before that), and disables it when the toggle is off.
  void _syncPush(UserProfile p) {
    final push = _push;
    if (push == null) return;
    final verified = _auth.isEmailVerified;
    final key = '${p.id}|${p.pushEnabled}|$verified';
    if (key == _pushKey) return;
    _pushKey = key;
    if (!p.pushEnabled) {
      unawaited(push.disable(p.id));
    } else if (verified) {
      unawaited(push.enable(p.id));
    }
  }

  @override
  Future<void> close() {
    _authSub?.cancel();
    _profileSub?.cancel();
    _cancelMissingProfileTimer();
    return super.close();
  }
}
