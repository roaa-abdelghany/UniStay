// ignore_for_file: subtype_of_sealed_class

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

// What a session leaves on the device once it ends (sign out, account deletion, or the server ending
// it), and that the next sign-in of the same run works. The real [FirebaseAuthRepository],
// [SessionCache], [SessionCubit] and [LocalStore] run against stand-ins for the Firebase calls.
//
// Time is the test runner's fake clock: a wait runs every timer and callback due in it, however busy
// the machine is.
// The database stand-in behaves as the Android and iOS plugins do: it caches what is read, refuses
// to clear while running, and starts again at the first use after a terminate.

class _Db implements FirebaseFirestore {
  final server = <String, Map<String, dynamic>>{};

  /// What is on the device's disk.
  final cache = <String, Map<String, dynamic>>{};
  final log = <String>[];

  /// A native instance exists.
  bool running = false;

  /// Completes the next [terminate]; null to complete at once.
  Completer<void>? terminating;

  /// How many [clearPersistence] calls are still to fail.
  int clearFailures = 0;
  bool pendingNeverSent = false;

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) => _Collection(this, path);

  @override
  Future<void> terminate() async {
    log.add('terminate');
    await terminating?.future;
    running = false;
  }

  @override
  Future<void> clearPersistence() async {
    if (running || clearFailures > 0) {
      if (clearFailures > 0) clearFailures--;
      throw FirebaseException(plugin: 'cloud_firestore', code: 'failed-precondition');
    }
    log.add('clear');
    cache.clear();
  }

  @override
  Future<void> waitForPendingWrites() => pendingNeverSent ? Completer<void>().future : Future<void>.value();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Collection implements CollectionReference<Map<String, dynamic>> {
  _Collection(this.db, this.path);
  final _Db db;

  @override
  final String path;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? id]) => _Doc(db, '$path/$id');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Doc implements DocumentReference<Map<String, dynamic>> {
  _Doc(this.db, this.path);
  final _Db db;

  @override
  final String path;

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    db.running = true;
    db.log.add('get $path');
    final data = db.server[path];
    if (data != null) db.cache[path] = data;
    return _Snapshot(data);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Snapshot implements DocumentSnapshot<Map<String, dynamic>> {
  _Snapshot(this._data);
  final Map<String, dynamic>? _data;

  @override
  bool get exists => _data != null;

  @override
  Map<String, dynamic>? data() => _data;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Metadata implements UserMetadata {
  _Metadata(this.lastSignInTime);

  @override
  final DateTime? lastSignInTime;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _User implements User {
  _User(this._auth, this.uid, this.signedInAt);
  final _Auth _auth;
  final DateTime signedInAt;

  @override
  final String uid;

  @override
  UserMetadata get metadata => _Metadata(signedInAt);

  @override
  Future<void> delete() async {
    _auth.deleted.add(uid);
    _auth.emit(null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Credential implements UserCredential {
  _Credential(this.user);

  @override
  final User user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Signs in the account named by the address (`a@x.test` is `a`).
class _Auth implements FirebaseAuth {
  final _changes = StreamController<User?>.broadcast();
  final deleted = <String>[];
  Duration signedInAgo = Duration.zero;

  @override
  User? currentUser;

  void emit(User? user) {
    currentUser = user;
    _changes.add(user);
  }

  User restore(String uid) => currentUser = _User(this, uid, DateTime.now().subtract(signedInAgo));

  @override
  Stream<User?> authStateChanges() async* {
    yield currentUser;
    yield* _changes.stream;
  }

  @override
  Future<UserCredential> signInWithEmailAndPassword({required String email, required String password}) async {
    final user = _User(this, email.split('@').first, DateTime.now().subtract(signedInAgo));
    emit(user);
    return _Credential(user);
  }

  @override
  Future<void> signOut() async => emit(null);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Google implements GoogleSignIn {
  int signOuts = 0;

  @override
  Future<GoogleSignInAccount?> signOut() async {
    signOuts++;
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The profile, read through the same database.
class _Users implements UserRepository {
  _Users(this.db);
  final _Db db;

  @override
  Stream<UserProfile?> watchProfile(String uid) async* {
    final snapshot = await db.collection('users').doc(uid).get();
    yield snapshot.exists ? UserProfile.fromMap(uid, snapshot.data()!) : null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A test on the fake clock. [_settle] and [_done] move it.
void _test(String description, Future<void> Function() body) => testWidgets(description, (tester) async {
      _tester = tester;
      _closers.clear();
      _arrange();
      await body();
      // Not awaited: they end on the fake clock, with whatever is still waiting (a timeout that never
      // mattered).
      for (final close in _closers) {
        unawaited(close());
      }
      await tester.pump(const Duration(minutes: 1));
    });

/// What a test leaves open.
final _closers = <Future<void> Function()>[];

late WidgetTester _tester;

/// Set by [main]: makes the stand-ins afresh, inside the test so that they run on its clock.
late void Function() _arrange;

/// Runs everything due in the next 40 ms.
Future<void> _settle() => _tester.pump(const Duration(milliseconds: 40));

/// [work]'s result, moving the clock until it has one.
Future<T> _done<T>(Future<T> work) async {
  var finished = false;
  final result = work.whenComplete(() => finished = true);
  // Its error, if any, is thrown below, where it is awaited.
  result.ignore();
  for (var step = 0; !finished && step < 1000; step++) {
    await _tester.pump(const Duration(milliseconds: 1));
  }
  expect(finished, isTrue, reason: 'still waiting after a second');
  return result;
}

Future<Set<String>> _localKeys() async =>
    (await SharedPreferences.getInstance()).getKeys().where((k) => k.startsWith('v1/')).toSet();

Future<String?> _owner() async => (await SharedPreferences.getInstance()).getString(SessionCache.ownerKey);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Db db;
  late _Auth auth;
  late _Google google;
  late LocalStore local;

  SessionCache cache({bool persistent = true}) => SessionCache(
        clear: () async {
          await db.terminate();
          await db.clearPersistence();
        },
        sendPending: db.waitForPendingWrites,
        persistent: persistent,
        settle: const Duration(milliseconds: 5),
      );

  FirebaseAuthRepository repository([SessionCache? kept]) =>
      FirebaseAuthRepository(auth: auth, db: db, google: google, cache: kept ?? cache());

  /// A web build's cache: [restarts] counts the times the page was started afresh.
  var restarts = 0;
  SessionCache pageCache() => SessionCache(
        clear: () async => restarts++,
        sendPending: db.waitForPendingWrites,
        persistent: false,
        settle: const Duration(milliseconds: 5),
      );

  _arrange = () {
    SharedPreferences.setMockInitialValues({});
    db = _Db();
    for (final uid in ['a', 'b']) {
      db.server['users/$uid'] = {'name': uid.toUpperCase(), 'email': '$uid@x.test', 'role': 'student'};
    }
    auth = _Auth();
    google = _Google();
    local = LocalStore();
    restarts = 0;
  };

  /// An app: the repository, the session and what the device remembers.
  Future<(FirebaseAuthRepository, SessionCubit)> start() async {
    final accounts = repository();
    final session = SessionCubit(auth: accounts, users: _Users(db), local: local);
    _closers.add(session.close);
    await _settle();
    return (accounts, session);
  }

  Future<void> use(String uid) async {
    await local.write(uid, LocalStore.searchFilters, {'maxRent': 3000});
    await local.write(uid, LocalStore.bookingDraft('p1'), {'notes': 'private note of $uid'});
  }

  _test('after signing out, nothing of the account is left on the device, and the next account works', () async {
    final (accounts, session) = await start();
    await _done(accounts.signIn(email: 'a@x.test', password: 'secret'));
    await _settle();
    expect(session.state.profile?.id, 'a');
    await _done(use('a'));
    expect(db.cache.keys, contains('users/a'));
    expect(await _localKeys(), hasLength(2));

    await _done(accounts.signOut());
    await _settle();

    expect(session.state.status, SessionStatus.unauthenticated);
    expect(db.cache, isEmpty);
    expect(await _localKeys(), isEmpty);
    expect(await _owner(), '');
    expect(google.signOuts, 1);

    // In the same run: another account, then the first again.
    await _done(accounts.signIn(email: 'b@x.test', password: 'secret'));
    await _settle();
    expect(session.state.profile?.id, 'b');
    expect(db.cache.keys, ['users/b']);

    await _done(accounts.signOut());
    await _settle();
    await _done(accounts.signIn(email: 'a@x.test', password: 'secret'));
    await _settle();
    expect(session.state.profile?.id, 'a');
    expect(db.cache.keys, ['users/a']);
  });

  _test('signing in again at once waits for the clear, which the reads after it cannot disturb', () async {
    final (accounts, session) = await start();
    await _done(accounts.signIn(email: 'a@x.test', password: 'secret'));
    await _settle();
    db.log.clear();
    final held = db.terminating = Completer<void>();

    await _done(accounts.signOut());
    var signedIn = false;
    final again = accounts.signIn(email: 'b@x.test', password: 'secret').then((_) => signedIn = true);
    await _settle();
    // Still clearing: nothing is signed in or read meanwhile.
    expect(signedIn, isFalse);
    expect(db.log, ['terminate']);
    expect(auth.currentUser, isNull);

    held.complete();
    db.terminating = null;
    await _done(again);
    await _settle();

    expect(db.log.take(2), ['terminate', 'clear']);
    expect(db.log.skip(2), everyElement('get users/b'));
    expect(session.state.profile?.id, 'b');
    expect(db.cache.keys, ['users/b']);
  });

  _test('deleting the account deletes the login only, signs out of Google and clears the device', () async {
    final (accounts, session) = await start();
    await _done(accounts.signIn(email: 'a@x.test', password: 'secret'));
    await _settle();
    await _done(use('a'));
    db.log.clear();

    await _done(accounts.deleteAccount());
    await _settle();

    // Nothing was read or written for the deletion: the server does it all.
    expect(db.log, ['terminate', 'clear']);
    expect(auth.deleted, ['a']);
    expect(google.signOuts, 1);
    expect(session.state.status, SessionStatus.unauthenticated);
    expect(db.cache, isEmpty);
    expect(await _localKeys(), isEmpty);

    await _done(accounts.signIn(email: 'b@x.test', password: 'secret'));
    await _settle();
    expect(session.state.profile?.id, 'b');
  });

  _test('an old sign-in cannot delete the account, and nothing changes', () async {
    auth.signedInAgo = const Duration(minutes: 6);
    final (accounts, session) = await start();
    await _done(accounts.signIn(email: 'a@x.test', password: 'secret'));
    await _settle();
    await _done(use('a'));
    db.log.clear();

    await _done(expectLater(accounts.deleteAccount(),
        throwsA(isA<AppFailure>().having((f) => f.code, 'code', FailureCodes.reauthRequired))));
    await _settle();

    expect(auth.deleted, isEmpty);
    expect(google.signOuts, 0);
    expect(db.log, isEmpty);
    expect(session.state.profile?.id, 'a');
    expect(await _localKeys(), hasLength(2));
  });

  _test('a session the server ended is cleared too', () async {
    final (accounts, session) = await start();
    await _done(accounts.signIn(email: 'a@x.test', password: 'secret'));
    await _settle();
    await _done(use('a'));

    auth.emit(null);
    await _settle();

    expect(session.state.status, SessionStatus.unauthenticated);
    expect(db.cache, isEmpty);
    expect(await _localKeys(), isEmpty);
  });

  _test('a session that ended while the app was closed is cleared at the next start', () async {
    SharedPreferences.setMockInitialValues({
      SessionCache.ownerKey: 'a',
      'v1/a/search': '{"savedAt":1,"value":{}}',
    });
    db.cache['users/a'] = {'name': 'A'};

    final (accounts, session) = await start();

    expect(session.state.status, SessionStatus.unauthenticated);
    expect(db.cache, isEmpty);
    expect(await _localKeys(), isEmpty);

    await _done(accounts.signIn(email: 'b@x.test', password: 'secret'));
    await _settle();
    expect(session.state.profile?.id, 'b');
  });

  _test('a restored session keeps its own cache', () async {
    SharedPreferences.setMockInitialValues({SessionCache.ownerKey: 'a'});
    db.cache['users/a'] = {'name': 'A'};
    auth.restore('a');

    final (_, session) = await start();

    expect(session.state.profile?.id, 'a');
    expect(db.log, ['get users/a']);
  });

  _test('a restored session of another account than the cache was for starts from a clear cache', () async {
    SharedPreferences.setMockInitialValues({SessionCache.ownerKey: 'a'});
    db.cache['users/a'] = {'name': 'A'};
    auth.restore('b');

    final (_, session) = await start();

    expect(db.log, ['terminate', 'clear', 'get users/b']);
    expect(db.cache.keys, ['users/b']);
    expect(session.state.profile?.id, 'b');
    expect(await _owner(), 'b');
  });

  _test('the signed-out state is passed on at once, an account only after the clear before it', () async {
    final accounts = repository();
    final seen = <String?>[];
    final subscription = accounts.authStateChanges().listen(seen.add);
    _closers.add(subscription.cancel);
    await _settle();
    auth.emit(auth.restore('a'));
    await _settle();
    final held = db.terminating = Completer<void>();

    auth.emit(null);
    await _settle();
    expect(seen, [null, 'a', null]);
    auth.emit(auth.restore('b'));
    await _settle();
    expect(seen, [null, 'a', null]);

    held.complete();
    await _settle();
    expect(seen, [null, 'a', null, 'b']);
  });

  group('a web build', () {
    Future<(FirebaseAuthRepository, SessionCubit)> startWeb({UserRole? only}) async {
      final accounts = repository(pageCache());
      final session = SessionCubit(auth: accounts, users: _Users(db), local: local, requiredRole: only);
      _closers.add(session.close);
      await _settle();
      return (accounts, session);
    }

    _test('starts the page afresh when a session ends: signing out, deletion, or the server', () async {
      for (final end in <Future<void> Function(FirebaseAuthRepository)>[
        (accounts) => accounts.signOut(),
        (accounts) => accounts.deleteAccount(),
        (accounts) async => auth.emit(null),
      ]) {
        restarts = 0;
        auth.currentUser = null;
        final (accounts, session) = await startWeb();
        await _done(accounts.signIn(email: 'a@x.test', password: 'secret'));
        await _settle();
        await _done(use('a'));
        expect(restarts, 0);

        await _done(end(accounts));
        await _settle();

        expect(restarts, 1);
        expect(await _localKeys(), isEmpty);
        expect(session.state.status, SessionStatus.unauthenticated);
        await _done(session.close());
      }
      // The database itself is never terminated: a web instance could not be used again.
      expect(db.log, isNot(contains('terminate')));
    });

    _test('not when it starts signed out, nor when a session is restored', () async {
      await startWeb();
      expect(restarts, 0);
      auth.restore('a');
      final (_, session) = await startWeb();
      expect(session.state.profile?.id, 'a');
      expect(restarts, 0);
    });

    _test('not for a sign-in that is refused, so that its reason stays on screen', () async {
      for (final only in [null, UserRole.landlord]) {
        final (accounts, session) = await startWeb(only: only);

        await _done(expectLater(
            accounts.signIn(email: 'a@x.test', password: 'secret', role: UserRole.landlord),
            throwsA(isA<AppFailure>().having((f) => f.code, 'code', FailureCodes.studentAccountOnly))));
        await _settle();

        expect(restarts, 0);
        expect(session.state.status, SessionStatus.unauthenticated);
        await _done(session.close());
      }
    });

    _test('and again for the next session after a refused one', () async {
      final (accounts, _) = await startWeb();
      await _done(expectLater(accounts.signIn(email: 'a@x.test', password: 'secret', role: UserRole.landlord),
          throwsA(isA<AppFailure>())));
      await _settle();
      await _done(accounts.signIn(email: 'a@x.test', password: 'secret'));
      await _settle();
      await _done(accounts.signOut());
      await _settle();
      expect(restarts, 1);
    });

    _test('says when changes have not reached the server', () async {
      db.pendingNeverSent = true;
      expect(await _done(pageCache().flush(const Duration(milliseconds: 10))), isFalse);
    });
  });

  group('the cache', () {
    _test('a clear that fails is tried again, and again at the next start', () async {
      SharedPreferences.setMockInitialValues({SessionCache.ownerKey: 'a'});
      db.cache['users/a'] = {'name': 'A'};
      db.clearFailures = 2;
      await _done(cache().sync(() => null));
      expect(db.cache, isEmpty);

      SharedPreferences.setMockInitialValues({SessionCache.ownerKey: 'a'});
      db.cache['users/a'] = {'name': 'A'};
      db.clearFailures = 3;
      await _done(cache().sync(() => null));
      expect(db.cache, isNotEmpty);
      expect(await _owner(), 'a');

      // The next start.
      await _done(cache().sync(() => null));
      expect(db.cache, isEmpty);
      expect(await _owner(), '');
    });

    _test('a device with nothing recorded is cleared when nobody is signed in', () async {
      db.cache['users/a'] = {'name': 'A'};
      db.clearFailures = 3;
      final kept = cache();
      await _done(kept.sync(() => null));
      expect(db.cache, isNotEmpty);

      // The failure is remembered, even though no owner was.
      await _done(kept.sync(() => 'b'));
      expect(db.cache, isEmpty);
      expect(await _owner(), 'b');
    });

    _test('the account that signs in again while the clear waits keeps its cache', () async {
      SharedPreferences.setMockInitialValues({SessionCache.ownerKey: 'a'});
      db.cache['users/a'] = {'name': 'A'};
      final answers = <String?>[null, 'a'];
      await _done(cache().sync(() => answers.length > 1 ? answers.removeAt(0) : answers.single));
      expect(db.log, isEmpty);
      expect(db.cache, isNotEmpty);
    });

    _test('says when changes have not reached the server', () async {
      final accounts = repository();
      expect(await _done(accounts.hasUnsentChanges()), isFalse, reason: 'nobody is signed in');
      auth.restore('a');
      expect(await _done(accounts.hasUnsentChanges()), isFalse);
      db.pendingNeverSent = true;
      expect(await _done(cache().flush(const Duration(milliseconds: 10))), isFalse);
    });
  });
}
