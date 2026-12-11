import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

const _me = UserProfile(id: 'l1', name: 'Karim Mansour', email: 'karim@homes.test', role: UserRole.landlord);

ChatMessage _message(int i, {String peer = 's1', String peerName = 'Sara Ali', bool read = true}) =>
    ChatMessage(
      id: '$peer-$i',
      threadId: ChatMessage.threadIdFor('p1', 'l1', peer),
      propertyId: 'p1',
      propertyTitle: 'Nile View Flat',
      senderId: peer,
      senderName: peerName,
      receiverId: 'l1',
      receiverName: _me.name,
      text: 'message $i from $peer',
      createdAt: 1700000000000 + i,
      read: read,
    );

/// Serves [all] (oldest first) the way the repository does: only the newest `limit` of each query.
class _Chat extends UnusedChatRepository {
  _Chat(this.all, {List<BlockedUser> blocked = const [], List<Conversation>? records})
      : _blocked = [...blocked],
        records = records ?? recordsOf(all);

  final List<ChatMessage> all;

  /// The conversation records, the one last written in first.
  final List<Conversation> records;
  final List<BlockedUser> _blocked;
  final _blockChanges = StreamController<List<BlockedUser>>.broadcast();
  final limits = <int>[];

  List<ChatMessage> _newest(Iterable<ChatMessage> from, int limit) {
    final list = from.toList();
    return list.length > limit ? list.sublist(list.length - limit) : list;
  }

  @override
  Stream<List<Conversation>> watchConversations(String uid, {required int limit}) {
    limits.add(limit);
    return Stream.value(records.take(limit).toList());
  }

  @override
  Stream<List<ChatMessage>> watchThread(String uid, String threadId, {required int limit}) =>
      Stream.value(_newest(all.where((m) => m.threadId == threadId), limit));

  @override
  Stream<List<ChatMessage>> watchUnread(String uid, {required int limit}) =>
      Stream.value(_newest(all.where((m) => !m.read), limit));

  @override
  Stream<List<BlockedUser>> watchBlocked(String uid) async* {
    yield [..._blocked];
    yield* _blockChanges.stream;
  }

  @override
  Future<void> block(String uid, BlockedUser other) async {
    _blocked.add(other);
    _blockChanges.add([..._blocked]);
  }

  @override
  Future<void> unblock(String uid, String otherId) async {
    _blocked.removeWhere((b) => b.id == otherId);
    _blockChanges.add([..._blocked]);
  }

  @override
  Future<void> markThreadRead(String threadId, String uid) async {}

  /// How many sends are refused before they go through, as before the server has the contact.
  int refusals = 0;
  final sent = <ChatMessage>[];

  @override
  Future<void> send(ChatMessage message) async {
    if (refusals > 0) {
      refusals--;
      throw const AppFailure('refused', code: FailureCodes.notAccepted);
    }
    sent.add(message);
  }
}

Future<void> _pump(WidgetTester tester, _Chat chat, Widget screen, {Locale? locale, GoRouter? router}) async {
  tester.view.physicalSize = const Size(900, 8000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final auth = FakeAuthRepository(uid: _me.id);
  final services = UniStayServices(
    auth: auth,
    users: FakeUserRepository(profile: _me),
    properties: FakePropertyRepository(),
    reviews: UnusedReviewRepository(),
    bookings: UnusedBookingRepository(),
    chat: chat,
    notifications: UnusedNotificationRepository(),
    reports: UnusedReportRepository(),
    admin: UnusedAdminRepository(),
    devices: FakeDeviceRepository(),
    push: FakePushGateway(),
  );
  final session = SessionCubit(auth: auth, users: services.users, requiredRole: UserRole.landlord);
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  final conversations = ConversationsCubit(session: session, chat: chat);
  final unread = UnreadMessagesCubit(session: session, chat: chat);
  final blocked = BlockedCubit(session: session, chat: chat);
  final outbox = ChatOutboxCubit(session: session, actions: services.actions);
  addTearDown(() async {
    await outbox.close();
    await conversations.close();
    await unread.close();
    await blocked.close();
    await session.close();
  });
  await tester.pumpWidget(RepositoryProvider.value(
    value: services,
    child: MultiBlocProvider(
      providers: [
        BlocProvider.value(value: session),
        BlocProvider.value(value: conversations),
        BlocProvider.value(value: unread),
        BlocProvider.value(value: blocked),
        BlocProvider.value(value: outbox),
      ],
      child: router != null
          ? MaterialApp.router(
              locale: locale,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              routerConfig: router,
            )
          : MaterialApp(
              locale: locale,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: screen,
            ),
    ),
  ));
  await tester.pumpAndSettle();
}

ChatArgs get _args => ChatArgs(
      threadId: ChatMessage.threadIdFor('p1', 'l1', 's1'),
      propertyId: 'p1',
      propertyTitle: 'Nile View Flat',
      peerId: 's1',
      peerName: 'Sara Ali',
    );

void main() {
  testWidgets('the conversation list reads a page of records and loads more', (tester) async {
    // More conversations than a page: the oldest is one page further.
    final chat = _Chat([
      for (var i = 0; i <= PageSizes.conversations; i++) _message(i, peer: 'p$i', peerName: 'Person $i'),
    ]);
    await _pump(tester, chat, const MessagesScreen());

    expect(chat.limits, [PageSizes.conversations]);
    expect(find.text('Person ${PageSizes.conversations}'), findsOneWidget);
    expect(find.text('Person 0'), findsNothing);
    expect(tester.getTopLeft(find.text('Person 2')).dy, lessThan(tester.getTopLeft(find.text('Person 1')).dy));

    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();

    expect(chat.limits.last, PageSizes.conversations * 2);
    expect(find.text('Person 0'), findsOneWidget);
    expect(find.text('Load more'), findsNothing);
  });

  testWidgets('a conversation stays listed however many messages follow it', (tester) async {
    final chat = _Chat([
      _message(0, peer: 's2', peerName: 'Quiet Since'),
      for (var i = 1; i <= 500; i++) _message(i),
    ]);
    await _pump(tester, chat, const MessagesScreen());

    expect(find.text('Quiet Since'), findsOneWidget);
    expect(find.text('message 500 from s1'), findsOneWidget);
    expect(find.text('Load more'), findsNothing);
  });

  group('the unread count of a row', () {
    Conversation record(int unread) => Conversation(
          id: ChatMessage.threadIdFor('p1', 'l1', 's1'),
          participants: const ['l1', 's1'],
          names: const {'l1': 'Karim Mansour', 's1': 'Sara Ali'},
          propertyId: 'p1',
          propertyTitle: 'Nile View Flat',
          lastText: 'hello',
          lastSenderId: 's1',
          updatedAt: 1700000000000,
          unread: {'l1': unread},
        );
    Finder badge(int count) => find.widgetWithText(CountBadge, '$count');

    testWidgets("is the record's", (tester) async {
      final chat = _Chat([for (var i = 0; i < 3; i++) _message(i, read: false)], records: [record(3)]);
      await _pump(tester, chat, const MessagesScreen());
      expect(badge(3), findsOneWidget);
    });

    testWidgets('goes as soon as this device has marked the messages read', (tester) async {
      // The record has not caught up yet.
      final chat = _Chat([_message(1)], records: [record(2)]);
      await _pump(tester, chat, const MessagesScreen());
      expect(find.byType(CountBadge), findsNothing);
    });

    testWidgets("is the record's when there are too many unread to tell", (tester) async {
      final chat = _Chat(
        [for (var i = 0; i < PageSizes.unread; i++) _message(i, peer: 's9', read: false)],
        records: [record(2)],
      );
      await _pump(tester, chat, const MessagesScreen());
      expect(badge(2), findsOneWidget);
    });
  });

  for (final locale in const [Locale('en'), Locale('ar')]) {
    testWidgets('a conversation about a removed listing says so and takes no message (${locale.languageCode})',
        (tester) async {
      final l = lookupAppLocalizations(locale);
      final removed = Conversation(
        id: _args.threadId,
        participants: const ['l1', 's1'],
        names: const {'l1': 'Karim Mansour', 's1': 'Sara Ali'},
        propertyId: 'p1',
        propertyTitle: 'Nile View Flat',
        lastText: 'message 1 from s1',
        lastSenderId: 's1',
        updatedAt: 1700000000001,
        listingRemoved: true,
      );
      final chat = _Chat([_message(1)], records: [removed]);
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const MessagesScreen()),
        GoRoute(
          path: SharedRoutes.chat,
          builder: (_, s) => ChatScreen(args: s.extra! as ChatArgs, onViewProperty: (_, __) {}),
        ),
      ]);
      addTearDown(router.dispose);
      await _pump(tester, chat, const SizedBox(), locale: locale, router: router);

      // An English title is isolated inside the Arabic label.
      final title = isolateUserText(
          'Nile View Flat', locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr);
      expect(find.text(l.chatListingRemovedLabel(title)), findsOneWidget);
      await tester.tap(find.text('Sara Ali'));
      await tester.pumpAndSettle();

      expect(find.text('message 1 from s1'), findsOneWidget);
      expect(find.text(l.chatListingRemovedNote), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.text(l.chatViewProperty), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a conversation with a deleted account says so', (tester) async {
    final chat = _Chat([_message(1, peerName: '')]);
    await _pump(tester, chat, const MessagesScreen());

    final l = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l.deletedUser), findsOneWidget);
  });

  testWidgets("a blocked person's conversation is hidden until unblocked", (tester) async {
    final chat = _Chat(
      [_message(1), _message(2, peer: 's2', peerName: 'Spam Account', read: false)],
      blocked: const [BlockedUser(id: 's2', name: 'Spam Account', createdAt: 1)],
    );
    await _pump(tester, chat, const MessagesScreen());

    expect(find.text('Sara Ali'), findsOneWidget);
    expect(find.text('Spam Account'), findsNothing);

    await tester.tap(find.text('Blocked people (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unblock'));
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    expect(find.text('Spam Account'), findsWidgets);
    expect(find.text('Blocked people (1)'), findsNothing);
  });

  testWidgets('a conversation loads older messages on request', (tester) async {
    final chat = _Chat([for (var i = 0; i < PageSizes.thread + 5; i++) _message(i)]);
    await _pump(tester, chat, ChatScreen(args: _args));

    expect(find.text('message 0 from s1'), findsNothing);
    // The list is reversed, so scrolling towards the older messages goes the positive way.
    await tester.scrollUntilVisible(find.text('Load older messages'), 400,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Load older messages'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('message 0 from s1'), 400,
        scrollable: find.byType(Scrollable).first);

    // The row stays for the layout's sake; the button can no longer be used.
    expect(find.text('Load older messages').hitTestable(), findsNothing);
  });

  testWidgets("a landlord's refused first reply keeps the text and says to try again", (tester) async {
    final chat = _Chat([_message(1)])..refusals = 1;
    await _pump(tester, chat, ChatScreen(args: _args));
    final l = lookupAppLocalizations(const Locale('en'));

    await tester.enterText(find.byType(TextField), 'Yes, come and see it.');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text(l.failureReplyNotAccepted), findsOneWidget);
    expect(find.text('Yes, come and see it.'), findsOneWidget);
    expect(chat.sent, isEmpty);

    // A few seconds later the same text goes.
    await tester.pump(const Duration(seconds: 6));
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(chat.sent.single.text, 'Yes, come and see it.');
    expect(find.text(l.failureReplyNotAccepted), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
  });

  testWidgets('blocking from the conversation hides their messages and the message box', (tester) async {
    final chat = _Chat([_message(1)]);
    await _pump(tester, chat, ChatScreen(args: _args));
    expect(find.text('message 1 from s1'), findsOneWidget);

    await tester.tap(find.byTooltip('Block'));
    await tester.pumpAndSettle();
    expect(find.text('Block Sara Ali?'), findsOneWidget);
    await tester.tap(find.text('Block'));
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    expect(find.text('You blocked Sara Ali.'), findsOneWidget);
    expect(find.text('message 1 from s1'), findsNothing);
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.text('Unblock'));
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('message 1 from s1'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });
}
