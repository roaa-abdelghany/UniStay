import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// The longest sign-out waits for [PushGateway.disable]. The delete needs the server to answer,
/// so offline it would otherwise keep the user signed in.
const Duration pushCleanupTimeout = Duration(seconds: 3);

/// What [PushGateway.enable] achieved.
enum PushOutcome {
  /// This device is registered for push.
  registered,

  /// The user refused notifications for the app (the device setting must change).
  denied,

  /// Push cannot be used here (no FCM, web without a key, or the registration failed).
  unavailable,
}

/// What the app needs from push notifications. Tests use a fake.
abstract interface class PushGateway {
  /// Asks for permission and registers this device for [uid]. Never throws.
  Future<PushOutcome> enable(String uid);

  /// Whether notifications are refused for the app on this device, so enabling cannot work until
  /// the device setting changes. `false` when push is unavailable here. Never throws.
  Future<bool> isPermissionBlocked();

  /// Unregisters this device and drops its token. Never throws.
  Future<void> disable(String uid);

  /// Drops the token of a registration whose session has ended, so nothing sent to it arrives.
  /// Needs no signed-in user. Never throws.
  Future<void> invalidate();

  /// Messages that arrive while the app is open.
  Stream<({String title, String body, PushTarget? target})> get foreground;

  /// Where the notifications the user taps lead: the one that started the app, and every one tapped
  /// while it was in the background. Listen once. (A web build is opened by its service worker, at
  /// an address with the same ids; nothing arrives here.)
  Stream<PushTarget> get opened;
}

/// FCM-backed [PushGateway]. Every call is best-effort: a failure leaves the app working
/// without push and never surfaces an error.
///
/// [enable], [disable] and [invalidate] run one at a time, and no step waits without limit, so a
/// call stuck offline cannot stop a later clean-up. The device remembers (across restarts) whom
/// its token is registered for: that token is deleted before another account registers.
class PushService implements PushGateway {
  PushService(this._messaging, this._devices,
      {Duration stepTimeout = const Duration(seconds: 10), Stream<RemoteMessage>? tapped})
      : _stepTimeout = stepTimeout,
        _tapped = tapped;

  /// Notifications tapped while the app was in the background (FCM's own stream by default).
  final Stream<RemoteMessage>? _tapped;

  final FirebaseMessaging? _messaging;
  final DeviceRepository _devices;
  final Duration _stepTimeout;

  /// Web push needs this VAPID key (`--dart-define=FCM_VAPID_KEY=...`); without it web is a no-op.
  static const String _vapidKey = String.fromEnvironment('FCM_VAPID_KEY');

  /// Stored: the account the token was last registered for, until the token is deleted.
  static const String _registeredKey = 'push.registeredUid';

  /// Stored in place of the account once its session has ended and the token may still exist.
  static const _someone = '-';

  /// Stored: the token still has to be deleted.
  static const String _deletePendingKey = 'push.deletePending';

  String? _uid;
  String? _token;
  StreamSubscription<String>? _refreshSub;

  /// Raised by every [disable] and [invalidate]: an [enable] started before it must not register.
  int _generation = 0;

  /// The last queued step.
  Future<void> _queue = Future<void>.value();

  /// A token delete that has not finished. It can outlive the step that started it.
  Future<bool>? _deleting;

  String get _platform => kIsWeb ? 'web' : defaultTargetPlatform.name;

  String? get _webKeyOrNull => kIsWeb ? _vapidKey : null;

  bool get _supported => !kIsWeb || _vapidKey.isNotEmpty;

  /// Runs [step] after the steps already queued. Errors are swallowed.
  Future<void> _serial(Future<void> Function() step) =>
      _queue = _queue.then((_) => step()).catchError((Object _) {});

  @override
  Future<PushOutcome> enable(String uid) async {
    final messaging = _messaging;
    if (messaging == null || !_supported) return PushOutcome.unavailable;
    final generation = _generation;
    try {
      // Outside the queue: the permission prompt may stay open for a long time.
      final settings = await messaging.requestPermission();
      final status = settings.authorizationStatus;
      if (status == AuthorizationStatus.denied) return PushOutcome.denied;
      if (status != AuthorizationStatus.authorized &&
          status != AuthorizationStatus.provisional) {
        return PushOutcome.unavailable;
      }
    } catch (_) {
      return PushOutcome.unavailable;
    }
    var registered = false;
    await _serial(() async {
      registered = await _register(messaging, uid, generation);
    });
    return registered ? PushOutcome.registered : PushOutcome.unavailable;
  }

  @override
  Future<bool> isPermissionBlocked() async {
    final messaging = _messaging;
    if (messaging == null || !_supported) return false;
    try {
      final settings = await messaging.getNotificationSettings();
      return settings.authorizationStatus == AuthorizationStatus.denied;
    } catch (_) {
      return false;
    }
  }

  /// Whether this device is now registered for [uid].
  Future<bool> _register(FirebaseMessaging messaging, String uid, int generation) async {
    bool cancelled() => generation != _generation;
    if (cancelled()) return false;
    final prefs = await SharedPreferences.getInstance();
    final registeredFor = prefs.getString(_registeredKey);
    // A token that belongs to someone else, or should already be gone, is deleted first. A
    // delete still running would also take the token registered now, so wait for it too.
    if (_deleting != null ||
        prefs.getBool(_deletePendingKey) == true ||
        (registeredFor != null && registeredFor != uid)) {
      if (!await _deleteToken(messaging, prefs)) return false;
    }
    if (cancelled()) return false;
    final token = await messaging.getToken(vapidKey: _webKeyOrNull).timeout(_stepTimeout);
    if (token == null || token.isEmpty || cancelled()) return false;
    await _removeCurrent();
    if (cancelled()) return false;
    // Stored before registering: an interrupted registration must still be cleaned up.
    await prefs.setString(_registeredKey, uid);
    if (cancelled()) return false;
    _uid = uid;
    _token = token;
    _refreshSub ??= messaging.onTokenRefresh.listen(_onRefresh, onError: (_) {});
    await _devices.register(uid, token, _platform).timeout(_stepTimeout);
    return true;
  }

  @override
  Future<void> disable(String uid) {
    // Taken before the first await: sign-out may stop waiting, and a late continuation must not
    // touch what a newer account has registered meanwhile.
    _generation++;
    final known = _token;
    // The caller's uid: the cached one may be from an earlier session.
    final owner = uid;
    final refresh = _refreshSub;
    _token = null;
    _uid = null;
    _refreshSub = null;
    return _serial(() async {
      await refresh?.cancel();
      final messaging = _messaging;
      if (messaging == null || !_supported) return;
      try {
        // The token may be unknown after a restart: ask FCM for this device's token.
        final token = known ??
            await messaging.getToken(vapidKey: _webKeyOrNull).timeout(_stepTimeout);
        if (token != null && token.isNotEmpty) {
          await _devices.unregister(owner, token).timeout(_stepTimeout);
        }
      } catch (_) {}
      // Even if the record could not be removed, the token itself stops working.
      await _deleteIfRegistered(messaging);
    });
  }

  @override
  Future<void> invalidate() {
    _generation++;
    final refresh = _refreshSub;
    _token = null;
    _uid = null;
    _refreshSub = null;
    return _serial(() async {
      await refresh?.cancel();
      final messaging = _messaging;
      if (messaging != null) await _deleteIfRegistered(messaging);
    });
  }

  @override
  Stream<({String title, String body, PushTarget? target})> get foreground {
    if (_messaging == null) return const Stream.empty();
    return FirebaseMessaging.onMessage.map((message) => (
          title: message.notification?.title ?? '',
          body: message.notification?.body ?? '',
          target: PushTarget.fromData(message.data),
        ));
  }

  @override
  Stream<PushTarget> get opened {
    final messaging = _messaging;
    if (messaging == null) return const Stream.empty();
    late final StreamController<PushTarget> out;
    StreamSubscription<RemoteMessage>? later;
    void pass(RemoteMessage? message) {
      final target = message == null ? null : PushTarget.fromData(message.data);
      if (target != null && !out.isClosed) out.add(target);
    }

    out = StreamController<PushTarget>(
      onListen: () async {
        try {
          // Listening comes first, so that no tap falls between the two.
          later = (_tapped ?? FirebaseMessaging.onMessageOpenedApp).listen(pass, onError: (Object _) {});
          pass(await messaging.getInitialMessage());
        } catch (_) {
          // Push is best-effort: the app then opens where it normally does.
        }
      },
      onCancel: () => later?.cancel(),
    );
    return out.stream;
  }

  /// Does nothing when this device never registered, so a signed-out start costs no FCM work.
  /// Called when a session ends: whose the token was is not kept, only that it has to go.
  Future<void> _deleteIfRegistered(FirebaseMessaging messaging) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_registeredKey) == null && prefs.getBool(_deletePendingKey) != true) {
      return;
    }
    // Matches no account, so the token is deleted before any account registers.
    await prefs.setString(_registeredKey, _someone);
    await _deleteToken(messaging, prefs);
  }

  /// Whether the token is gone. After a failure or a timeout the stored mark stays, so the next
  /// call retries, or waits for the delete that is still running.
  Future<bool> _deleteToken(FirebaseMessaging messaging, SharedPreferences prefs) async {
    await prefs.setBool(_deletePendingKey, true);
    final deleting = _deleting ??=
        _delete(messaging, prefs).whenComplete(() => _deleting = null);
    return deleting.timeout(_stepTimeout, onTimeout: () => false);
  }

  Future<bool> _delete(FirebaseMessaging messaging, SharedPreferences prefs) async {
    try {
      await messaging.deleteToken();
      await prefs.remove(_registeredKey);
      await prefs.remove(_deletePendingKey);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _onRefresh(String token) {
    final generation = _generation;
    return _serial(() async {
      final uid = _uid;
      if (uid == null || generation != _generation) return;
      final old = _token;
      _token = token;
      await _devices.register(uid, token, _platform).timeout(_stepTimeout);
      if (old != null && old != token) {
        await _devices.unregister(uid, old).timeout(_stepTimeout);
      }
    });
  }

  Future<void> _removeCurrent() async {
    final uid = _uid;
    final token = _token;
    if (uid != null && token != null) {
      try {
        await _devices.unregister(uid, token).timeout(_stepTimeout);
      } catch (_) {}
    }
  }
}
