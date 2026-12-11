import 'dart:async';

import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

// Small hand-written fakes for the repository contracts used by the shared
// screens. Members a test does not exercise go through noSuchMethod, so an
// unexpected call fails loudly.

class FakeAuthRepository implements AuthRepository {
  /// [uid] is the signed-in user reported by [authStateChanges]; null means signed out.
  FakeAuthRepository({this.uid});

  final String? uid;
  final signInCalls = <String>[];
  final resetEmails = <String>[];
  final passwordChanges = <String>[];

  /// Completes the pending sign-in. Left open so a test can submit twice.
  final signInGate = Completer<UserProfile>();

  /// When set, [sendPasswordReset] throws it.
  AppFailure? resetFailure;

  @override
  Stream<String?> authStateChanges() => Stream.value(uid);

  @override
  String? get currentUserId => uid;

  @override
  Future<UserProfile> signIn({required String email, required String password, UserRole? role}) {
    signInCalls.add(email);
    return signInGate.future;
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    if (resetFailure != null) throw resetFailure!;
    resetEmails.add(email);
  }

  @override
  Future<void> changePassword(String newPassword) async => passwordChanges.add(newPassword);

  @override
  Future<void> signOut() async {}

  /// Verification state the test sets; [reloadEmailVerification] reports it.
  bool emailVerified = true;
  final verificationEmailsSent = <String>[];

  @override
  bool get isEmailVerified => emailVerified;

  @override
  String? get currentEmail => uid == null ? null : 'user@example.test';

  @override
  Future<void> sendEmailVerification() async => verificationEmailsSent.add('sent');

  @override
  Future<bool> reloadEmailVerification() async => emailVerified;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeUserRepository implements UserRepository {
  FakeUserRepository({this.profile});

  final UserProfile? profile;
  final saved = <UserProfile>[];

  @override
  Stream<UserProfile?> watchProfile(String uid) => Stream.value(profile);

  @override
  Future<void> saveProfile(UserProfile profile) async => saved.add(profile);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakePropertyRepository implements PropertyRepository {
  final contactSyncedFor = <String>[];

  /// What [updateLandlordContact] reports as not updated.
  List<String> contactFailures = const [];

  /// Makes [updateLandlordContact] fail altogether.
  bool failContactSync = false;

  @override
  Future<List<String>> updateLandlordContact(UserProfile landlord) async {
    if (failContactSync) throw StateError('network down');
    contactSyncedFor.add(landlord.id);
    return contactFailures;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Records push enable/disable calls; foreground messages come from [foregroundMessages].
class FakePushGateway implements PushGateway {
  final enabled = <String>[];
  final disabled = <String>[];
  final foregroundMessages = StreamController<({String title, String body, PushTarget? target})>.broadcast();
  final tapped = StreamController<PushTarget>.broadcast();

  /// What [enable] reports.
  PushOutcome outcome = PushOutcome.registered;

  /// What [isPermissionBlocked] reports.
  bool permissionBlocked = false;

  @override
  Future<PushOutcome> enable(String uid) async {
    enabled.add(uid);
    return outcome;
  }

  @override
  Future<bool> isPermissionBlocked() async => permissionBlocked;

  @override
  Future<void> disable(String uid) async => disabled.add(uid);

  @override
  Future<void> invalidate() async {}

  @override
  Stream<({String title, String body, PushTarget? target})> get foreground => foregroundMessages.stream;

  @override
  Stream<PushTarget> get opened => tapped.stream;
}

class FakeDeviceRepository implements DeviceRepository {
  @override
  Future<void> register(String uid, String token, String platform) async {}

  @override
  Future<void> unregister(String uid, String token) async {}
}

class UnusedReviewRepository implements ReviewRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class UnusedBookingRepository implements BookingRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class UnusedChatRepository implements ChatRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The records the server would keep for [messages], the one last written in first.
List<Conversation> recordsOf(Iterable<ChatMessage> messages) {
  final threads = <String, List<ChatMessage>>{};
  for (final m in messages) {
    threads.putIfAbsent(m.threadId, () => []).add(m);
  }
  return [
    for (final e in threads.entries) _recordOf(e.key, [...e.value]..sort((a, b) => a.createdAt - b.createdAt)),
  ]..sort((a, b) => b.updatedAt - a.updatedAt);
}

Conversation _recordOf(String id, List<ChatMessage> oldestFirst) {
  final last = oldestFirst.last;
  return Conversation(
    id: id,
    participants: [last.senderId, last.receiverId]..sort(),
    names: {last.senderId: last.senderName, last.receiverId: last.receiverName},
    propertyId: last.propertyId,
    propertyTitle: last.propertyTitle,
    lastText: last.text,
    lastSenderId: last.senderId,
    updatedAt: last.createdAt,
    unread: {
      for (final uid in [last.senderId, last.receiverId])
        uid: oldestFirst.where((m) => m.receiverId == uid && !m.read).length,
    },
  );
}

class UnusedNotificationRepository implements NotificationRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class UnusedReportRepository implements ReportRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class UnusedAdminRepository implements AdminRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Wires the fakes into the same container the apps use.
UniStayServices fakeServices({
  required FakeAuthRepository auth,
  FakeUserRepository? users,
  FakePropertyRepository? properties,
  FakePushGateway? push,
  ResendCooldown? cooldown,
}) =>
    UniStayServices(
      auth: auth,
      users: users ?? FakeUserRepository(),
      properties: properties ?? FakePropertyRepository(),
      reviews: UnusedReviewRepository(),
      bookings: UnusedBookingRepository(),
      chat: UnusedChatRepository(),
      notifications: UnusedNotificationRepository(),
      reports: UnusedReportRepository(),
      admin: UnusedAdminRepository(),
      devices: FakeDeviceRepository(),
      push: push ?? FakePushGateway(),
      verificationEmail: cooldown,
    );
