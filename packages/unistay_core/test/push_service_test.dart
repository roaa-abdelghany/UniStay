import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

const _step = Duration(milliseconds: 40);

class _Settings implements NotificationSettings {
  _Settings(this.authorizationStatus);

  @override
  final AuthorizationStatus authorizationStatus;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// One device's FCM: a token that lives until deleted. Every call is appended to [log].
class _Messaging implements FirebaseMessaging {
  _Messaging(this.log);

  final List<String> log;
  var _next = 1;
  String? _token;

  /// What the device reports for the permission.
  AuthorizationStatus status = AuthorizationStatus.authorized;

  /// When set, the next calls wait for it.
  Completer<void>? holdGetToken;
  Completer<void>? holdDelete;
  bool failDelete = false;

  @override
  Future<NotificationSettings> requestPermission({
    bool alert = true,
    bool announcement = false,
    bool badge = true,
    bool carPlay = false,
    bool criticalAlert = false,
    bool providesAppNotificationSettings = false,
    bool provisional = false,
    bool sound = true,
  }) async =>
      _Settings(status);

  @override
  Future<NotificationSettings> getNotificationSettings() async => _Settings(status);

  @override
  Future<String?> getToken({String? vapidKey}) async {
    log.add('getToken');
    await holdGetToken?.future;
    return _token ??= 'token-${_next++}';
  }

  @override
  Future<void> deleteToken() async {
    log.add('deleteToken');
    await holdDelete?.future;
    if (failDelete) throw StateError('offline');
    _token = null;
  }

  @override
  Stream<String> get onTokenRefresh => const Stream.empty();

  /// The notification that started the app.
  RemoteMessage? initial;

  @override
  Future<RemoteMessage?> getInitialMessage() async => initial;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Devices implements DeviceRepository {
  _Devices(this.log);

  final List<String> log;
  bool hangRegister = false;
  bool hangUnregister = false;
  bool failUnregister = false;

  @override
  Future<void> register(String uid, String token, String platform) async {
    log.add('register:$uid:$token');
    if (hangRegister) await Completer<void>().future;
  }

  @override
  Future<void> unregister(String uid, String token) async {
    log.add('unregister:$uid:$token');
    if (hangUnregister) await Completer<void>().future;
    if (failUnregister) throw StateError('refused');
  }
}

void main() {
  late List<String> log;
  late _Messaging messaging;
  late _Devices devices;
  late PushService push;

  PushService service() => PushService(messaging, devices, stepTimeout: _step);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    log = [];
    messaging = _Messaging(log);
    devices = _Devices(log);
    push = service();
  });

  group('tapped notifications', () {
    const booking = PushTarget(kind: PushKind.booking, uid: 'a', id: 'b1');

    test('the one that started the app and those tapped later are passed on', () async {
      final tapped = StreamController<RemoteMessage>.broadcast();
      final messaging = _Messaging([])..initial = RemoteMessage(data: booking.toData());
      final service = PushService(messaging, _Devices([]), tapped: tapped.stream);
      final seen = <PushTarget>[];
      final subscription = service.opened.listen(seen.add);
      await Future<void>.delayed(_step);

      tapped.add(const RemoteMessage(data: {'kind': 'verification', 'uid': 'a'}));
      // Nothing is opened for a payload that names no known thing.
      tapped.add(const RemoteMessage(data: {'kind': 'booking', 'uid': 'a', 'id': 'https://evil.test/x'}));
      tapped.add(const RemoteMessage(data: {'url': 'https://evil.test'}));
      await Future<void>.delayed(_step);

      expect(seen, [booking, const PushTarget(kind: PushKind.verification, uid: 'a')]);
      await subscription.cancel();
    });

    test('there are none where push is unavailable', () async {
      expect(await PushService(null, _Devices([])).opened.toList(), isEmpty);
    });
  });

  test('once a session has ended, the account the token was for is not kept on the device', () async {
    final log = <String>[];
    final messaging = _Messaging(log);
    final service = PushService(messaging, _Devices(log), stepTimeout: _step);
    await service.enable('secret-uid');
    messaging.failDelete = true;

    await service.invalidate();

    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys()) {
      expect('${prefs.get(key)}', isNot(contains('secret-uid')), reason: key);
    }
    // The delete is still owed: nobody registers until it succeeds.
    expect(await service.enable('secret-uid'), PushOutcome.unavailable);
    messaging.failDelete = false;
    expect(await service.enable('secret-uid'), PushOutcome.registered);
  });

  test('enable reports that the device registered', () async {
    expect(await push.enable('a'), PushOutcome.registered);
  });

  test('enable reports a refused permission and registers nothing', () async {
    messaging.status = AuthorizationStatus.denied;

    expect(await push.enable('a'), PushOutcome.denied);
    expect(await push.isPermissionBlocked(), isTrue);
    expect(log, isEmpty);
  });

  test('a permission that is allowed is not reported as blocked', () async {
    expect(await push.isPermissionBlocked(), isFalse);
  });

  test('disable removes the record of the uid the caller names', () async {
    await push.enable('a');
    log.clear();

    await push.disable('b');

    expect(log.first, 'unregister:b:token-1');
  });

  test('signing out removes the record, then deletes the token', () async {
    await push.enable('a');
    log.clear();

    await push.disable('a');

    expect(log, ['unregister:a:token-1', 'deleteToken']);
  });

  test('the token is deleted even when the record cannot be removed', () async {
    await push.enable('a');
    for (final hang in [false, true]) {
      devices.failUnregister = !hang;
      devices.hangUnregister = hang;
      await push.enable('a');
      log.clear();

      await push.disable('a');

      expect(log.last, 'deleteToken');
    }
  });

  test('an ended session drops the token without touching any record', () async {
    await push.enable('a');
    log.clear();

    await push.invalidate();

    expect(log, ['deleteToken']);
  });

  test('a device that never registered does no token work when signed out', () async {
    await push.invalidate();
    expect(log, isEmpty);
  });

  test('after a restart the next account only registers once the old token is gone', () async {
    await push.enable('a');
    log.clear();

    await service().enable('b');

    expect(log, ['deleteToken', 'getToken', 'register:b:token-2']);
  });

  test('a failed delete blocks the next account and is retried', () async {
    await push.enable('a');
    messaging.failDelete = true;
    await push.invalidate();
    log.clear();

    await push.enable('b');
    expect(log, ['deleteToken']);

    messaging.failDelete = false;
    log.clear();
    await push.enable('b');
    expect(log, ['deleteToken', 'getToken', 'register:b:token-2']);
  });

  test('a delete that is still running blocks registration instead of hitting the new token',
      () async {
    await push.enable('a');
    messaging.holdDelete = Completer<void>();
    await push.invalidate();
    log.clear();

    await push.enable('b');
    expect(log, isEmpty);

    messaging.holdDelete!.complete();
    await Future<void>.delayed(_step);
    await push.enable('b');
    expect(log, ['getToken', 'register:b:token-2']);
  });

  test('signing out while the token is being fetched registers nothing', () async {
    messaging.holdGetToken = Completer<void>();
    final enabling = push.enable('a');
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final disabling = push.disable('a');
    messaging.holdGetToken!.complete();
    await enabling;
    await disabling;

    expect(log.where((l) => l.startsWith('register')), isEmpty);
  });

  test('a registration stuck offline does not block signing out', () async {
    devices.hangRegister = true;
    unawaited(push.enable('a'));
    await Future<void>.delayed(const Duration(milliseconds: 5));

    await push.disable('a').timeout(const Duration(seconds: 2));

    expect(log.last, 'deleteToken');
  });
}
