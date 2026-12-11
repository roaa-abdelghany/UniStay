import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the app remembers on this device for one account, under the keys `v1/{uid}/{kind}`: the
/// search filters, the comparison, the listings not wanted as recommendations, what recommendations
/// learned, the home screen's listings and unsent drafts.
/// Never a password, a token or identity data.
///
/// One thing outlasts a sign out: that an account's favorites were checked here (see
/// [favoritesRepaired]), kept as a digest of the account id and nothing else.
///
/// It is a convenience only: when storage fails, nothing is remembered and nothing is thrown.
class LocalStore {
  LocalStore({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  /// The search filters and sort order.
  static const searchFilters = 'search';

  /// The listings selected for comparison.
  static const compare = 'compare';

  /// The listings the student marked "Not interested".
  static const notInterested = 'not-interested';

  /// What recommendations learned from the student's actions, and whether they may.
  static const learning = 'learning';

  /// The listings the home screen loaded last, which it shows again for a while instead of reading
  /// them anew.
  static const homeFeed = 'home-feed';

  /// The unsent note of a booking or visit request for one listing.
  static String bookingDraft(String propertyId) => '${_drafts}booking/$propertyId';

  /// The unpublished review of one listing.
  static String reviewDraft(String propertyId) => '${_drafts}review/$propertyId';

  /// A draft left unchanged for longer than this is discarded.
  static const draftLifetime = Duration(days: 14);

  static const _root = 'v1/';
  static const _drafts = 'draft/';

  /// Outside [_root], so that signing out leaves it.
  static const _repaired = 'repaired-favorites';

  /// How many accounts [_repaired] remembers, the latest.
  static const _repairedKept = 20;

  static String _digest(String uid) => sha256.convert(utf8.encode(uid)).toString().substring(0, 24);

  /// Whether the favorites of [uid] were checked on this device before.
  Future<bool> favoritesRepaired(String uid) async =>
      await _inTurn<bool>((prefs) async => prefs.getStringList(_repaired)?.contains(_digest(uid)) ?? false) ?? false;

  Future<void> markFavoritesRepaired(String uid) => _inTurn<bool>((prefs) {
        final digest = _digest(uid);
        final kept = [...?prefs.getStringList(_repaired)?.where((d) => d != digest), digest];
        return prefs.setStringList(
            _repaired, kept.length > _repairedKept ? kept.sublist(kept.length - _repairedKept) : kept);
      });

  final DateTime Function() _clock;

  /// Accounts that were cleared and have not signed in since. A screen that is still closing must
  /// not write their data back.
  final _cleared = <String>{};

  /// The last operation asked for.
  Future<void>? _last;

  /// Runs [body] after everything asked for before it, so that a write cannot overtake a clear.
  Future<T?> _inTurn<T>(Future<T?> Function(SharedPreferences prefs) body) {
    final previous = _last;
    Future<T?> run() async {
      if (previous != null) await previous;
      try {
        return await body(await SharedPreferences.getInstance());
      } catch (_) {
        return null;
      }
    }

    final result = run();
    _last = result;
    return result;
  }

  static String _prefix(String uid) => '$_root$uid/';

  /// The value saved under [key]; null when there is none, it cannot be read, or it is a draft
  /// past its lifetime.
  Map<String, dynamic>? _value(SharedPreferences prefs, String key, {required bool draft}) {
    try {
      final saved = prefs.getString(key);
      if (saved == null) return null;
      final entry = jsonDecode(saved) as Map<String, dynamic>;
      final age = _clock().millisecondsSinceEpoch - (entry['savedAt'] as int);
      if (draft && age > draftLifetime.inMilliseconds) return null;
      return entry['value'] as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  /// What [uid] saved as [kind]. What can no longer be used is removed.
  Future<Map<String, dynamic>?> read(String uid, String kind) => _inTurn((prefs) async {
        final key = '${_prefix(uid)}$kind';
        final value = _value(prefs, key, draft: kind.startsWith(_drafts));
        if (value == null && prefs.containsKey(key)) await prefs.remove(key);
        return value;
      });

  /// Saves [value], which must be JSON. Ignored for an account that has been cleared.
  Future<void> write(String uid, String kind, Map<String, Object?> value) {
    if (_cleared.contains(uid)) return Future.value();
    return _inTurn((prefs) => prefs.setString(
          '${_prefix(uid)}$kind',
          jsonEncode({'savedAt': _clock().millisecondsSinceEpoch, 'value': value}),
        ));
  }

  Future<void> remove(String uid, String kind) => _inTurn((prefs) => prefs.remove('${_prefix(uid)}$kind'));

  /// [uid] is signed in: whatever other accounts left on this device goes, and so do old drafts.
  Future<void> open(String uid) {
    _cleared.remove(uid);
    return _inTurn<bool>((prefs) async {
      final own = _prefix(uid);
      for (final key in prefs.getKeys().where((k) => k.startsWith(_root)).toList()) {
        final expired = key.startsWith('$own$_drafts') && _value(prefs, key, draft: true) == null;
        if (!key.startsWith(own) || expired) await prefs.remove(key);
      }
      return true;
    });
  }

  /// Forgets everything saved for any account: nobody is signed in.
  Future<void> clearAll() => _inTurn<bool>((prefs) async {
        for (final key in prefs.getKeys().where((k) => k.startsWith(_root)).toList()) {
          await prefs.remove(key);
        }
        return true;
      });

  /// Forgets everything saved for [uid], who signed out or deleted the account.
  Future<void> clear(String uid) {
    _cleared.add(uid);
    return _inTurn<bool>((prefs) async {
      for (final key in prefs.getKeys().where((k) => k.startsWith(_prefix(uid))).toList()) {
        await prefs.remove(key);
      }
      return true;
    });
  }
}
