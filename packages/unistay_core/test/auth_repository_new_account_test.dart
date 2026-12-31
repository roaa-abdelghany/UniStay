// ignore_for_file: subtype_of_sealed_class

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

// Which profile and role [FirebaseAuthRepository] writes for a new account, against hand-written stand-ins
// for the few Firebase calls it makes.

/// Documents by path; [writes] lists the paths written, in order.
class _Db implements FirebaseFirestore {
  final docs = <String, Map<String, dynamic>>{};
  final writes = <String>[];
  final reads = <String>[];

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) => _Collection(this, path);

  @override
  WriteBatch batch() => _Batch(this);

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
    db.reads.add(path);
    return _Snapshot(db.docs[path]);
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

class _Batch implements WriteBatch {
  _Batch(this.db);

  final _Db db;
  final _sets = <String, Map<String, dynamic>>{};

  @override
  void set<T>(DocumentReference<T> document, T data, [SetOptions? options]) =>
      _sets[document.path] = data as Map<String, dynamic>;

  @override
  Future<void> commit() async {
    db.docs.addAll(_sets);
    db.writes.addAll(_sets.keys);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _User implements User {
  bool deleted = false;

  @override
  String get uid => 'g1';

  @override
  String? get displayName => 'Nour Ali';

  @override
  String? get email => 'Nour@Example.com';

  @override
  String? get phoneNumber => null;

  @override
  String? get photoURL => null;

  @override
  Future<void> delete() async => deleted = true;

  @override
  Future<void> updateDisplayName(String? displayName) async {}

  int verificationEmails = 0;

  @override
  Future<void> sendEmailVerification([ActionCodeSettings? actionCodeSettings]) async => verificationEmails++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Credential implements UserCredential {
  _Credential(this.user, this._isNew);

  final bool _isNew;

  @override
  final User user;

  @override
  AdditionalUserInfo? get additionalUserInfo => AdditionalUserInfo(isNewUser: _isNew);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth implements FirebaseAuth {
  _Auth({this.isNew = true});

  final bool isNew;
  final user = _User();
  int signOutCalls = 0;

  @override
  Future<UserCredential> signInWithCredential(AuthCredential credential) async => _Credential(user, isNew);

  @override
  Future<UserCredential> createUserWithEmailAndPassword({required String email, required String password}) async =>
      _Credential(user, true);

  @override
  Future<UserCredential> signInWithEmailAndPassword({required String email, required String password}) async =>
      _Credential(user, false);

  @override
  Future<void> signOut() async => signOutCalls++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _GoogleTokens implements GoogleSignInAuthentication {
  @override
  String? get accessToken => 'access';

  @override
  String? get idToken => 'id';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _GoogleAccount implements GoogleSignInAccount {
  @override
  Future<GoogleSignInAuthentication> get authentication async => _GoogleTokens();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Google implements GoogleSignIn {
  @override
  Future<GoogleSignInAccount?> signIn() async => _GoogleAccount();

  @override
  Future<GoogleSignInAccount?> signOut() async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Db db;
  late _Auth auth;
  late int asked;

  /// The role each question came with; null when the user was to choose it.
  late List<UserRole?> offered;

  FirebaseAuthRepository repository() => FirebaseAuthRepository(
        auth: auth,
        db: db,
        google: _Google(),
        // Nothing is cached here (see session_end_test.dart).
        cache: SessionCache(clear: () async {}, sendPending: () async {}, persistent: false),
      );

  Future<UserRole?> Function(UserRole?) answer(UserRole? role) => (fixed) async {
        asked++;
        offered.add(fixed);
        expect(db.writes, isEmpty, reason: 'asked before anything is created');
        return role;
      };

  Future<UserProfile> google({
    UserRole role = UserRole.student,
    bool enforceRole = false,
    String language = 'en',
    Future<UserRole?> Function(UserRole?)? confirm,
  }) =>
      repository().signInWithGoogle(
        role: role,
        university: 'Cairo University',
        enforceRole: enforceRole,
        language: language,
        confirmNewAccount: confirm,
      );

  setUp(() {
    db = _Db();
    auth = _Auth();
    asked = 0;
    offered = [];
  });

  for (final role in UserRole.values) {
    test('a new account gets the chosen role (${role.name}), whatever the fallback says', () async {
      final profile = await google(
        role: role == UserRole.student ? UserRole.landlord : UserRole.student,
        language: 'ar',
        confirm: answer(role),
      );

      expect(asked, 1);
      expect(offered, [null]);
      expect(profile.role, role);
      expect(db.docs['users/g1']!['role'], role.value);
      expect(db.docs['users/g1']!['language'], 'ar');
      expect(db.docs['roles/g1'], {'role': role.value});
      expect(auth.signOutCalls, 0);
    });
  }

  test('cancelling creates nothing, removes the account just made, and signs out', () async {
    await expectLater(
      google(confirm: answer(null)),
      throwsA(isA<AppFailure>().having((f) => f.code, 'code', FailureCodes.googleCancelled)),
    );

    expect(db.writes, isEmpty);
    expect(auth.user.deleted, isTrue);
    expect(auth.signOutCalls, 1);
  });

  test('cancelling keeps an account that existed before this sign-in', () async {
    auth = _Auth(isNew: false);

    await expectLater(google(confirm: answer(null)), throwsA(isA<AppFailure>()));

    expect(db.writes, isEmpty);
    expect(auth.user.deleted, isFalse);
    expect(auth.signOutCalls, 1);
  });

  test('an account with a profile is not asked and keeps its role', () async {
    db.docs['users/g1'] = {'name': 'Nour', 'email': 'nour@example.com', 'role': 'landlord'};

    final profile = await google(confirm: answer(UserRole.student));

    expect(asked, 0);
    expect(profile.role, UserRole.landlord);
    expect(db.writes, isEmpty);
  });

  test('a stored role without a profile wins; the user is asked to agree to that role', () async {
    db.docs['roles/g1'] = {'role': 'landlord'};

    final profile = await google(confirm: answer(UserRole.student));

    expect(offered, [UserRole.landlord]);
    expect(profile.role, UserRole.landlord);
    expect(db.writes, ['users/g1']);
  });

  test('a stored role without a profile is not written after a cancel', () async {
    db.docs['roles/g1'] = {'role': 'landlord'};
    auth = _Auth(isNew: false);

    await expectLater(google(confirm: answer(null)), throwsA(isA<AppFailure>()));

    expect(db.writes, isEmpty);
    expect(auth.user.deleted, isFalse);
    expect(auth.signOutCalls, 1);
  });

  // Sign up: the terms were accepted on the form, so there is nothing to ask.
  test('without a question to ask, a new account gets the given role', () async {
    final profile = await google(role: UserRole.landlord);

    expect(profile.role, UserRole.landlord);
    expect(db.docs['roles/g1'], {'role': 'landlord'});
  });

  for (final role in UserRole.values) {
    final other = role == UserRole.student ? UserRole.landlord : UserRole.student;

    test('a single-role app (${role.name}) asks to agree to its own role before creating it', () async {
      final profile = await google(role: role, enforceRole: true, confirm: answer(other));

      // The answer is only a yes: the app's role stands.
      expect(offered, [role]);
      expect(profile.role, role);
      expect(db.docs['users/g1']!['role'], role.value);
      expect(db.docs['roles/g1'], {'role': role.value});
    });

    test('a single-role app (${role.name}) creates nothing after a cancel', () async {
      await expectLater(
        google(role: role, enforceRole: true, confirm: answer(null)),
        throwsA(isA<AppFailure>().having((f) => f.code, 'code', FailureCodes.googleCancelled)),
      );

      expect(db.writes, isEmpty);
      expect(auth.user.deleted, isTrue);
      expect(auth.signOutCalls, 1);
    });

    test('a single-role app (${role.name}) refuses an account of the other role without asking', () async {
      db.docs['roles/g1'] = {'role': other.value};

      await expectLater(
        google(role: role, enforceRole: true, confirm: answer(role)),
        throwsA(isA<AppFailure>().having(
            (f) => f.code,
            'code',
            other == UserRole.landlord ? FailureCodes.landlordAccountOnly : FailureCodes.studentAccountOnly)),
      );

      expect(asked, 0);
      expect(db.writes, isEmpty);
      expect(auth.signOutCalls, 1);
    });
  }

  test('sign up saves the language it was filled in', () async {
    await repository().signUp(
      name: 'Nour Ali',
      email: 'nour@example.com',
      password: 'secret123',
      role: UserRole.landlord,
      university: 'Cairo University',
      language: 'ar',
    );

    expect(db.docs['users/g1']!['language'], 'ar');
    expect(db.docs['roles/g1'], {'role': 'landlord'});
    expect(db.docs['users/g1']!['budget'], UserProfile.noBudget);
  });

  test('sign up saves the budget given', () async {
    await repository().signUp(
      name: 'Nour Ali',
      email: 'nour@example.com',
      password: 'secret123',
      role: UserRole.student,
      university: 'Cairo University, Giza',
      budget: 3500,
    );
    expect(db.docs['users/g1']!['budget'], 3500);
  });

  test('API-backed sign-up writes the profile without reading or writing Firestore', () async {
    UserProfile? saved;
    final profile = await FirebaseAuthRepository(
      auth: auth,
      db: db,
      google: _Google(),
      cache: SessionCache(clear: () async {}, sendPending: () async {}, persistent: false),
      profileWriter: (value) async => saved = value,
    ).signUp(
      name: 'Nour Ali',
      email: 'nour@example.com',
      password: 'secret123',
      role: UserRole.student,
      university: 'Cairo University',
    );

    expect(saved, profile);
    expect(db.reads, isEmpty);
    expect(db.writes, isEmpty);
    expect(auth.user.verificationEmails, 1);
  });

  test('API-backed sign-in loads the PostgreSQL profile without reading Firestore', () async {
    final expected = UserProfile(
      id: 'g1', name: 'Nour Ali', email: 'nour@example.com', role: UserRole.landlord,
    );
    final profile = await FirebaseAuthRepository(
      auth: auth,
      db: db,
      google: _Google(),
      cache: SessionCache(clear: () async {}, sendPending: () async {}, persistent: false),
      profileReader: (uid) async => uid == expected.id ? expected : null,
    ).signIn(email: 'nour@example.com', password: 'secret123', role: UserRole.landlord);

    expect(profile, expected);
    expect(db.reads, isEmpty);
    expect(db.writes, isEmpty);
  });

  test('API-backed sign-in rejects an account without a PostgreSQL profile and signs out', () async {
    final repository = FirebaseAuthRepository(
      auth: auth,
      db: db,
      google: _Google(),
      cache: SessionCache(clear: () async {}, sendPending: () async {}, persistent: false),
      profileReader: (_) async => null,
    );

    await expectLater(
      repository.signIn(email: 'nour@example.com', password: 'secret123'),
      throwsA(isA<AppFailure>()),
    );
    expect(auth.signOutCalls, 1);
    expect(db.reads, isEmpty);
    expect(db.writes, isEmpty);
  });

  for (final link in [true, false]) {
    test('sign up ${link ? 'emails the verification link' : 'leaves the email to the code screen'}', () async {
      await FirebaseAuthRepository(
        auth: auth,
        db: db,
        google: _Google(),
        cache: SessionCache(clear: () async {}, sendPending: () async {}, persistent: false),
        linkOnSignUp: link,
      ).signUp(
        name: 'Nour Ali',
        email: 'nour@example.com',
        password: 'secret123',
        role: UserRole.student,
        university: 'Cairo University, Giza',
      );
      expect(auth.user.verificationEmails, link ? 1 : 0);
    });
  }
}
