import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';

import 'page_restart.dart';

/// The Firestore cache on this device, kept to the account that is signed in: once its session ends
/// (sign out, account deletion, or the server ending it) the cache is dropped, writes that were
/// never sent included.
///
/// Android and iOS keep the cache on disk ([persistent]): it is deleted, and whose it is stays
/// recorded until that has worked. A web build keeps it in memory only (persistence is never
/// switched on), but the database holds there what it has read or written for as long as the page
/// lives, and a terminated web instance cannot be used again: the page is started afresh instead.
class SessionCache {
  SessionCache({
    required Future<void> Function() clear,
    required Future<void> Function() sendPending,
    bool persistent = !kIsWeb,
    Duration settle = const Duration(milliseconds: 500),
    Duration stepTimeout = const Duration(seconds: 10),
  })  : _clear = clear,
        _sendPending = sendPending,
        _persistent = persistent,
        _settle = settle,
        _stepTimeout = stepTimeout;

  /// Over the Firestore instance [db]. Terminating drops the native instance; the same Dart object
  /// starts a new one, with the same settings, at its next use.
  factory SessionCache.firestore(FirebaseFirestore db) => SessionCache(
        clear: kIsWeb
            ? () {
                restartPage();
                // The page is going: nothing waiting for this goes on in it.
                return Completer<void>().future;
              }
            : () async {
                await db.terminate();
                await db.clearPersistence();
              },
        sendPending: db.waitForPendingWrites,
      );

  /// Whose data the cache on disk may hold: an account id, or '' once cleared. Absent before this
  /// was ever recorded.
  static const ownerKey = 'cache.ownerUid';

  /// Recorded when a cache of unknown ownership could not be cleared: it matches no account.
  static const _unknown = '?';

  static const _attempts = 3;

  final Future<void> Function() _clear;
  final Future<void> Function() _sendPending;
  final bool _persistent;

  /// The wait before clearing, for the screens of the ended session to stop listening: a read made
  /// while the cache is being cleared starts the database again, and the clear then fails.
  final Duration _settle;
  final Duration _stepTimeout;

  /// The last step asked for.
  Future<void> _last = Future<void>.value();

  /// In memory only: whose data this page has read, and a sign-in that is being undone.
  String? _held;
  String? _released;

  /// Makes the cache fit the signed-in account, which [currentUid] gives when the turn comes: a
  /// cache of anyone else is dropped. Steps run one at a time, and the result completes when this
  /// one has. A clear that fails is tried again at the next call, at the latest when the app next
  /// starts, before anything is read. Never throws.
  Future<void> sync(String? Function() currentUid) => _last = _last
      .then((_) => _persistent ? _syncDisk(currentUid) : _syncPage(currentUid))
      .catchError((Object _) {});

  /// The sign-in of [uid] is refused and undone at once (the wrong app for its role, a cancelled
  /// sign-up). A web page is then not started afresh, which would lose the reason on screen; what it
  /// read of that account, its own profile, goes when the page is closed.
  void release(String uid) {
    _released = uid;
    if (_held == uid) _held = null;
  }

  /// Whether every write made on this device has reached the server, waiting up to [wait] for those
  /// on the way.
  Future<bool> flush(Duration wait) async {
    try {
      await _sendPending().timeout(wait);
      return true;
    } on TimeoutException {
      return false;
    } catch (_) {
      // The database cannot say; signing out is not held up for it.
      return true;
    }
  }

  Future<void> _syncPage(String? Function() currentUid) async {
    final uid = currentUid();
    final held = _held;
    if (held != null && uid != held) {
      await Future<void>.delayed(_settle);
      // Signed in again meanwhile, or released: nothing to start afresh for.
      if (_held != held || currentUid() == held) return;
      _held = null;
      await _clear();
      return;
    }
    if (uid == null) {
      _released = null;
    } else if (uid != _released) {
      _held = uid;
    }
  }

  Future<void> _syncDisk(String? Function() currentUid) async {
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {
      // Nothing is remembered: a signed-out cache is then cleared every time.
    }
    var uid = currentUid();
    final owner = prefs?.getString(ownerKey);
    if (uid != null && (owner == uid || owner == '' || owner == null)) {
      // Nothing of another account is known to be there. (A cache from before this was recorded is
      // deleted when this session ends.)
      if (owner != uid) await prefs?.setString(ownerKey, uid);
      return;
    }
    if (uid == null && owner == '') return;

    for (var attempt = 1; attempt <= _attempts; attempt++) {
      if (_settle > Duration.zero) await Future<void>.delayed(_settle);
      // The account may have signed in again meanwhile: its own cache stays.
      uid = currentUid();
      if (uid != null && uid == owner) return;
      try {
        await _clear().timeout(_stepTimeout);
        await prefs?.setString(ownerKey, currentUid() ?? '');
        return;
      } catch (_) {
        // Tried again; after the last attempt the old owner stays recorded.
      }
    }
    if (owner == null) await prefs?.setString(ownerKey, _unknown);
  }
}
