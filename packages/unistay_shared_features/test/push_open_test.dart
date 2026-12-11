// Tapping a push notification: the route is built from the ids it carries, opens what it is about,
// waits for sign-in when needed, and opens nothing for another account.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

const _me = UserProfile(id: 's1', name: 'Sara', email: 'sara@cu.edu.eg', role: UserRole.student);

class _Auth extends FakeAuthRepository {
  _Auth(this.current) : super(uid: current);

  String? current;
  final _states = StreamController<String?>.broadcast();

  @override
  Stream<String?> authStateChanges() async* {
    yield current;
    yield* _states.stream;
  }

  @override
  String? get currentUserId => current;

  void signInAs(String? uid) {
    current = uid;
    _states.add(uid);
  }
}

class _Chat extends UnusedChatRepository {
  final watched = <(String uid, String threadId)>[];

  /// What the conversation holds; empty for one whose messages are gone.
  List<ChatMessage> messages = const [
    ChatMessage(
      id: 'm1',
      threadId: 'p1__l1__s1',
      propertyId: 'p1',
      propertyTitle: 'Sunrise',
      senderId: 'l1',
      senderName: 'Karim',
      receiverId: 's1',
      receiverName: 'Sara',
      text: 'Hello',
      createdAt: 1,
      read: false,
    ),
  ];

  @override
  Stream<List<ChatMessage>> watchThread(String uid, String threadId, {required int limit}) async* {
    watched.add((uid, threadId));
    // An empty cache answers first.
    yield const [];
    yield messages;
  }

  @override
  Stream<List<Conversation>> watchConversations(String uid, {required int limit}) => Stream.value(const []);

  @override
  Stream<List<ChatMessage>> watchUnread(String uid, {required int limit}) => Stream.value(const []);

  @override
  Stream<List<BlockedUser>> watchBlocked(String uid) => Stream.value(const []);
}

class _Listings extends FakePropertyRepository {
  /// Whether the listing the conversation is about still exists.
  bool exists = true;

  @override
  Future<Property?> getById(String id) async => exists ? Property.fromMap(id, const {'title': 'Sunrise'}) : null;
}

class _Bookings extends UnusedBookingRepository {
  final asked = <String>[];
  Booking? booking;

  @override
  Stream<Booking?> watchById(String bookingId) {
    asked.add(bookingId);
    return Stream.value(booking);
  }
}

class _Notifications extends UnusedNotificationRepository {
  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) => Stream.value(const []);
}

const _booking = Booking(
  id: 'b1',
  propertyId: 'p1',
  propertyTitle: 'Sunrise',
  propertyPhoto: '',
  propertyRent: 1,
  studentId: 's1',
  studentName: 'Sara',
  studentPhone: '',
  landlordId: 'l1',
  kind: BookingKind.visit,
  date: '2099-01-01',
  timeSlot: '10:00 AM',
  roomOption: '',
  notes: '',
  status: BookingStatus.pending,
  createdAt: 1,
  studentVerified: true,
);

void main() {
  late _Auth auth;
  late _Chat chat;
  late _Bookings bookings;
  late _Listings listings;
  late FakePushGateway push;
  late GoRouter router;
  final opened = <Booking?>[];

  /// The app root around a router with the real guard and push route, and plain screens.
  Future<void> pump(WidgetTester tester, {String? signedIn = 's1'}) async {
    auth = _Auth(signedIn);
    chat = _Chat();
    bookings = _Bookings()..booking = _booking;
    listings = _Listings();
    push = FakePushGateway();
    opened.clear();
    Widget page(String text) => Scaffold(appBar: AppBar(), body: Text(text));
    await tester.pumpWidget(UniStayAppRoot(
      services: UniStayServices(
        auth: auth,
        users: FakeUserRepository(profile: _me),
        properties: listings,
        reviews: UnusedReviewRepository(),
        bookings: bookings,
        chat: chat,
        notifications: _Notifications(),
        reports: UnusedReportRepository(),
        admin: UnusedAdminRepository(),
        devices: FakeDeviceRepository(),
        push: push,
      ),
      role: UserRole.student,
      title: 'UniStay',
      routerBuilder: (session) => router = GoRouter(
        initialLocation: '/home',
        refreshListenable: StreamListenable(session.stream),
        redirect: (context, state) => SharedRoutes.redirect(session.state, state, '/home',
            role: UserRole.student, returnPaths: [RegExp(r'^/(home|open)$')]),
        routes: [
          GoRoute(path: SharedRoutes.loading, builder: (_, __) => const Text('Loading')),
          GoRoute(path: SharedRoutes.welcome, builder: (_, __) => page('Welcome')),
          GoRoute(path: '/home', builder: (_, __) => page('Home')),
          GoRoute(path: SharedRoutes.messages, builder: (_, __) => page('Conversations')),
          GoRoute(
            path: SharedRoutes.chat,
            builder: (_, s) {
              final a = s.extra! as ChatArgs;
              return page('Chat ${a.threadId} ${a.propertyId} ${a.propertyTitle} ${a.peerId} ${a.peerName}'
                  '${a.listingRemoved ? ' (listing removed)' : ''}');
            },
          ),
          GoRoute(path: SharedRoutes.verification, builder: (_, __) => page('Verification screen')),
          GoRoute(path: SharedRoutes.notifications, builder: (_, __) => page('Inbox')),
          GoRoute(
            path: PushTarget.path,
            pageBuilder: (_, s) => openPushPage(
              s,
              OpenPushScreen(
                target: PushTarget.fromData(s.uri.queryParameters),
                home: '/home',
                openBooking: (router, booking) {
                  opened.add(booking);
                  router.go('/home');
                },
              ),
            ),
          ),
        ],
      ),
    ));
    // The loading spinner never settles, so frames are pumped.
    await _frames(tester);
  }

  const message = PushTarget(kind: PushKind.message, uid: 's1', id: 'p1__l1__s1');

  testWidgets('a message opens its conversation, above the conversation list', (tester) async {
    await pump(tester);

    push.tapped.add(message);
    await _frames(tester);

    expect(find.text('Chat p1__l1__s1 p1 Sunrise l1 Karim'), findsOneWidget);
    expect(chat.watched, [('s1', 'p1__l1__s1')]);

    router.pop();
    await _frames(tester);
    expect(find.text('Conversations'), findsOneWidget);
  });

  testWidgets('a message about a removed listing opens a chat that knows it is gone', (tester) async {
    await pump(tester);
    listings.exists = false;

    push.tapped.add(message);
    await _frames(tester);

    expect(find.text('Chat p1__l1__s1 p1 Sunrise l1 Karim (listing removed)'), findsOneWidget);
  });

  testWidgets('a conversation with no message left opens the list', (tester) async {
    await pump(tester);
    chat.messages = const [];

    push.tapped.add(message);
    await _frames(tester);
    await tester.pump(OpenPushScreen.lookupTimeout);
    await _frames(tester);

    expect(find.text('Conversations'), findsOneWidget);
  });

  testWidgets('a booking notice opens that request', (tester) async {
    await pump(tester);

    push.tapped.add(const PushTarget(kind: PushKind.booking, uid: 's1', id: 'b1'));
    await _frames(tester);

    expect(bookings.asked, ['b1']);
    expect(opened, [_booking]);
  });

  testWidgets("someone else's request is not opened", (tester) async {
    await pump(tester);
    bookings.booking = const Booking(
      id: 'b2',
      propertyId: 'p1',
      propertyTitle: 'Sunrise',
      propertyPhoto: '',
      propertyRent: 1,
      studentId: 'other',
      studentName: 'O',
      studentPhone: '',
      landlordId: 'l1',
      kind: BookingKind.visit,
      date: '2099-01-01',
      timeSlot: '10:00 AM',
      roomOption: '',
      notes: '',
      status: BookingStatus.pending,
      createdAt: 1,
      studentVerified: true,
    );

    push.tapped.add(const PushTarget(kind: PushKind.booking, uid: 's1', id: 'b2'));
    await _frames(tester);

    expect(opened, [null]);
  });

  testWidgets('a verification notice opens the verification screen', (tester) async {
    await pump(tester);

    push.tapped.add(const PushTarget(kind: PushKind.verification, uid: 's1'));
    await _frames(tester);

    expect(find.text('Verification screen'), findsOneWidget);
  });

  testWidgets('a notification for another account opens nothing of it', (tester) async {
    await pump(tester);

    push.tapped.add(const PushTarget(kind: PushKind.message, uid: 'x9', id: 'p1__l1__x9'));
    await _frames(tester);

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('That notification is for another account.'), findsOneWidget);
    expect(chat.watched, isEmpty);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('tapped while signed out, it opens after sign-in', (tester) async {
    await pump(tester, signedIn: null);

    push.tapped.add(message);
    await _frames(tester);
    expect(find.text('Welcome'), findsOneWidget);
    expect(chat.watched, isEmpty);

    auth.signInAs('s1');
    await _frames(tester);

    expect(find.text('Chat p1__l1__s1 p1 Sunrise l1 Karim'), findsOneWidget);
  });

  testWidgets('tapped before the session is known (a closed app), it opens once it is', (tester) async {
    await pump(tester);
    auth.signInAs(null);
    await _frames(tester);
    // The state of a starting app: signed in, the profile still on its way.
    auth.signInAs('s1');
    push.tapped.add(message);
    await _frames(tester);

    expect(find.text('Chat p1__l1__s1 p1 Sunrise l1 Karim'), findsOneWidget);
  });

  testWidgets('a link that names nothing known goes home', (tester) async {
    await pump(tester);

    router.go('/open?kind=url&uid=s1&id=https%3A%2F%2Fevil.test');
    await _frames(tester);

    expect(find.text('Home'), findsOneWidget);
  });
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
