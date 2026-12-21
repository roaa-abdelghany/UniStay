import 'dart:async';

import 'package:unistay_domain/unistay_domain.dart';

import 'api_client.dart';
import 'api_poll.dart';

/// Saved places served by the UniStay API (`/v1/favourites`), for builds with the `favourites` area on.
/// The rest of the profile (name, language, history, ...) stays where it is: [fallback] answers it, and the profile it
/// reports carries the API's saved places in place of its own list.
class ApiUserRepository implements UserRepository {
  ApiUserRepository(this._api, this.fallback, {this.pollEvery = const Duration(seconds: 30)});

  final ApiClient _api;
  final UserRepository fallback;
  final Duration pollEvery;

  List<String>? _known;
  final _changed = StreamController<void>.broadcast();

  Future<List<String>> _load() async {
    try {
      final list = (await _api.get('/v1/favourites/ids')) as List;
      return _known = [for (final id in list) '$id'];
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  @override
  Stream<UserProfile?> watchProfile(String uid) {
    late final StreamController<UserProfile?> c;
    final subs = <StreamSubscription<Object?>>[];
    var haveProfile = false;
    UserProfile? profile;
    void emit() {
      if (c.isClosed || !haveProfile) return;
      final saved = _known;
      c.add(profile != null && saved != null ? profile!.copyWith(favorites: saved) : profile);
    }

    c = StreamController<UserProfile?>(
      onListen: () {
        subs.add(fallback.watchProfile(uid).listen((p) {
          profile = p;
          haveProfile = true;
          emit();
        }, onError: c.addError));
        // The saved places arrive on their own; a failed read keeps what the profile has.
        subs.add(pollStream(_load, pollEvery).listen((_) => emit(), onError: (Object _) {}));
        subs.add(_changed.stream.listen((_) => emit()));
      },
      onCancel: () async {
        for (final s in subs) {
          await s.cancel();
        }
      },
    );
    return c.stream;
  }

  @override
  Future<void> saveProfile(UserProfile profile) => fallback.saveProfile(profile);

  @override
  Future<void> setFavorite(String uid, String propertyId, bool favorite) async {
    try {
      final path = '/v1/favourites/${Uri.encodeComponent(propertyId)}';
      if (favorite) {
        await _api.put(path);
      } else {
        await _api.delete(path);
      }
    } on ApiException catch (e) {
      throw e.toFailure();
    }
    final current = [...?_known]..remove(propertyId);
    _known = favorite ? [propertyId, ...current] : current;
    _changed.add(null);
  }

  @override
  Future<void> saveHistory(String uid, {List<String>? recentlyViewed, List<String>? recentSearches}) =>
      fallback.saveHistory(uid, recentlyViewed: recentlyViewed, recentSearches: recentSearches);

  @override
  Future<void> saveLanguage(String uid, String code) => fallback.saveLanguage(uid, code);

  /// The API does not need the marker the Firestore listing counts use.
  @override
  Future<void> repairFavorites(String uid, List<String> favorites) async {}

  @override
  Future<StudentCard?> studentCard(String studentId) => fallback.studentCard(studentId);

  @override
  Stream<Suspension?> watchSuspension(String uid) => fallback.watchSuspension(uid);

  @override
  Future<ReplyTime?> replyTime(String landlordId) => fallback.replyTime(landlordId);

  @override
  Future<AccountRestriction?> restriction(String uid) => fallback.restriction(uid);
}
