import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'fakes.dart';

const _student = UserProfile(id: 's1', name: 'Sara Ali', email: 'sara@uni.test', role: UserRole.student);
const _landlord = UserProfile(id: 'l1', name: 'Karim Mansour', email: 'karim@homes.test', role: UserRole.landlord);

final _en = lookupAppLocalizations(const Locale('en'));
final _ar = lookupAppLocalizations(const Locale('ar'));

/// [minute] minutes after midnight, [daysAgo] days ago.
int _at(int minute, {int daysAgo = 0}) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day - daysAgo, 0, minute).millisecondsSinceEpoch;
}

/// A message between the student and the landlord; from the landlord unless [mine].
ChatMessage _message(
  String id, {
  String? text,
  bool mine = false,
  int? createdAt,
  bool read = true,
  bool pending = false,
}) =>
    ChatMessage(
      id: id,
      threadId: ChatMessage.threadIdFor('p1', 'l1', 's1'),
      propertyId: 'p1',
      propertyTitle: 'Nile View Flat',
      senderId: mine ? 's1' : 'l1',
      senderName: mine ? _student.name : _landlord.name,
      receiverId: mine ? 'l1' : 's1',
      receiverName: mine ? _landlord.name : _student.name,
      text: text ?? 'message $id',
      createdAt: createdAt ?? _at(1),
      read: read,
      pending: pending,
    );

/// One query of the conversation, answered by the test.
class _Query {
  _Query(this.limit);

  final int limit;
  bool cancelled = false;
  late final controller = StreamController<List<ChatMessage>>(onCancel: () => cancelled = true);
}

/// Queries and sends wait for the test to answer them.
class _Chat extends UnusedChatRepository {
  _Chat({this.list = const []});

  /// What the conversation list reads.
  final List<ChatMessage> list;
  final queries = <_Query>[];
  final attempts = <({ChatMessage message, Completer<void> answer})>[];

  @override
  Stream<List<ChatMessage>> watchThread(String uid, String threadId, {required int limit}) {
    final query = _Query(limit);
    queries.add(query);
    return query.controller.stream;
  }

  @override
  Stream<List<Conversation>> watchConversations(String uid, {required int limit}) =>
      Stream.value(recordsOf(list));

  @override
  Stream<List<ChatMessage>> watchUnread(String uid, {required int limit}) =>
      Stream.value([for (final m in list) if (!m.read && m.receiverId == uid) m]);

  @override
  Stream<List<BlockedUser>> watchBlocked(String uid) => Stream.value(const []);

  @override
  Future<void> markThreadRead(String threadId, String uid) async {}

  @override
  Future<void> send(ChatMessage message) {
    final answer = Completer<void>();
    attempts.add((message: message, answer: answer));
    return answer.future;
  }
}

class _Reports extends UnusedReportRepository {
  final submitted = <MessageReport>[];

  @override
  Future<void> submitMessage(MessageReport report) async => submitted.add(report);
}

ChatArgs _args({UserProfile me = _student}) {
  final peer = me.id == 's1' ? _landlord : _student;
  return ChatArgs(
    threadId: ChatMessage.threadIdFor('p1', 'l1', 's1'),
    propertyId: 'p1',
    propertyTitle: 'Nile View Flat',
    peerId: peer.id,
    peerName: peer.name,
  );
}

Widget _chatScreen({UserProfile me = _student}) => ChatScreen(args: _args(me: me));

/// Shows [screen] on a small phone, signed in as [me]. Returns a way to show another screen with the
/// same cubits, as leaving a conversation and coming back does.
Future<Future<void> Function(Widget screen)> _pump(
  WidgetTester tester,
  _Chat chat,
  Widget screen, {
  UserProfile me = _student,
  Locale locale = const Locale('en'),
  ThemeData? theme,
  double textScale = 1,
  bool reducedMotion = false,
  _Reports? reports,
}) async {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final auth = FakeAuthRepository(uid: me.id);
  final services = UniStayServices(
    auth: auth,
    users: FakeUserRepository(profile: me),
    properties: FakePropertyRepository(),
    reviews: UnusedReviewRepository(),
    bookings: UnusedBookingRepository(),
    chat: chat,
    notifications: UnusedNotificationRepository(),
    reports: reports ?? UnusedReportRepository(),
    admin: UnusedAdminRepository(),
    devices: FakeDeviceRepository(),
    push: FakePushGateway(),
  );
  final session = SessionCubit(auth: auth, users: services.users, requiredRole: me.role);
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  final conversations = ConversationsCubit(session: session, chat: chat);
  final unread = UnreadMessagesCubit(session: session, chat: chat);
  final blocked = BlockedCubit(session: session, chat: chat);
  final outbox = ChatOutboxCubit(session: session, actions: services.actions);
  addTearDown(() async {
    await conversations.close();
    await unread.close();
    await blocked.close();
    await outbox.close();
    await session.close();
  });
  Future<void> show(Widget screen) async {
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
        child: MaterialApp(
          locale: locale,
          theme: theme ?? AppTheme.light,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale), disableAnimations: reducedMotion),
            child: child!,
          ),
          home: screen,
        ),
      ),
    ));
    await tester.pump();
  }

  await show(screen);
  return show;
}

/// Answers the newest query and settles the screen.
Future<void> _deliver(WidgetTester tester, _Chat chat, List<ChatMessage> messages) async {
  chat.queries.last.controller.add(messages);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _type(WidgetTester tester, String text, {String send = 'Send'}) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.tap(find.byTooltip(send));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _answer(WidgetTester tester, Completer<void> answer, [Object? failure]) async {
  failure == null ? answer.complete() : answer.completeError(failure);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

const _refused = AppFailure('refused', code: FailureCodes.notAccepted);

String _composer(WidgetTester tester) => tester.widget<TextField>(find.byType(TextField)).controller!.text;

Finder _tick(String label) => find.byWidgetPredicate((w) => w is Icon && w.semanticLabel == label);

ScrollPosition _position(WidgetTester tester) => tester
    .state<ScrollableState>(
        find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first)
    .position;

void main() {
  group('the conversation', () {
    testWidgets('opens at the newest message, at the bottom', (tester) async {
      final chat = _Chat();
      await _pump(tester, chat, _chatScreen());
      await _deliver(tester, chat, [for (var i = 0; i < 40; i++) _message('$i', createdAt: _at(i))]);

      expect(find.text('message 39'), findsOneWidget);
      expect(find.text('message 0'), findsNothing);
      expect(_position(tester).pixels, 0);
      expect(tester.getCenter(find.text('message 39')).dy,
          greaterThan(tester.getCenter(find.text('message 38')).dy));
    });

    testWidgets('a new message brings a reader of older ones back to the bottom', (tester) async {
      final chat = _Chat();
      await _pump(tester, chat, _chatScreen());
      final messages = [for (var i = 0; i < 40; i++) _message('$i', createdAt: _at(i))];
      await _deliver(tester, chat, messages);
      _position(tester).jumpTo(600);
      await tester.pump();

      await _deliver(tester, chat, [...messages, _message('40', createdAt: _at(40))]);
      await tester.pumpAndSettle();

      expect(_position(tester).pixels, 0);
      expect(find.text('message 40'), findsOneWidget);
    });

    testWidgets('loading older messages does not move the view', (tester) async {
      final all = [for (var i = 0; i < PageSizes.thread + 30; i++) _message('$i', createdAt: _at(i))];
      final page = all.sublist(30);
      final chat = _Chat();
      await _pump(tester, chat, _chatScreen());
      await _deliver(tester, chat, page);
      final button = find.text('Load older messages').hitTestable();
      await tester.scrollUntilVisible(button, 300, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();

      final oldest = find.text('message 30');
      final place = tester.getTopLeft(oldest);
      final offset = _position(tester).pixels;
      expect(find.text('Today'), findsOneWidget);

      await tester.tap(button);
      await tester.pump();

      // While the older ones are on their way: a spinner in the button's place, and the first
      // query still open, so its messages stay available to the second.
      expect(chat.queries.last.limit, PageSizes.thread * 2);
      expect(chat.queries.first.cancelled, isFalse);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(button, findsNothing);
      expect(tester.getTopLeft(oldest), place);

      // A first answer from the cache holds no more than what is on screen.
      await _deliver(tester, chat, page);
      expect(chat.queries.first.cancelled, isTrue);
      expect(tester.getTopLeft(oldest), place);

      await _deliver(tester, chat, all);
      await tester.pumpAndSettle();

      expect(tester.getTopLeft(oldest), place);
      expect(_position(tester).pixels, offset);
      // The older ones are above, and the day is now named over the very first.
      expect(tester.getTopLeft(find.text('message 29')).dy, lessThan(place.dy));
      expect(button, findsNothing);
    });

    testWidgets('finding nothing older does not move the view either', (tester) async {
      final page = [for (var i = 0; i < PageSizes.thread; i++) _message('$i', createdAt: _at(i))];
      final chat = _Chat();
      await _pump(tester, chat, _chatScreen());
      await _deliver(tester, chat, page);
      final button = find.text('Load older messages').hitTestable();
      await tester.scrollUntilVisible(button, 300, scrollable: find.byType(Scrollable).first);
      await tester.drag(find.byType(ListView), const Offset(0, 300));
      await tester.pumpAndSettle();
      final place = tester.getTopLeft(find.text('message 0'));

      await tester.tap(button);
      await tester.pump();
      expect(tester.getTopLeft(find.text('message 0')), place);
      await _deliver(tester, chat, page);
      await tester.pumpAndSettle();

      expect(tester.getTopLeft(find.text('message 0')), place);
      expect(button, findsNothing);
    });

    testWidgets('names each day and groups the messages of one sender', (tester) async {
      final chat = _Chat();
      await _pump(tester, chat, _chatScreen());
      final old = DateTime(2025, 3, 5, 12).millisecondsSinceEpoch;
      await _deliver(tester, chat, [
        _message('old', createdAt: old),
        _message('y', createdAt: _at(600, daysAgo: 1)),
        _message('a', createdAt: _at(1)),
        _message('b', createdAt: _at(2)),
        // Half an hour later: a new group.
        _message('c', createdAt: _at(32)),
        _message('d', createdAt: _at(33), mine: true),
      ]);

      expect(find.text(dateText(_en, old)), findsOneWidget);
      expect(find.text('Yesterday'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);

      Rect bubble(String id) => tester.getRect(find.ancestor(
          of: find.text('message $id'),
          matching: find.byWidgetPredicate((w) => w is Container && w.decoration is BoxDecoration)).first);
      expect(bubble('b').top - bubble('a').bottom, 2);
      expect(bubble('c').top - bubble('b').bottom, 12);
      expect(bubble('d').top - bubble('c').bottom, 12);

      // Only the last of a group has the pointed corner.
      BorderRadiusDirectional corners(String id) => (tester
          .widget<Container>(find.ancestor(
              of: find.text('message $id'),
              matching: find.byWidgetPredicate((w) => w is Container && w.decoration is BoxDecoration)).first)
          .decoration! as BoxDecoration)
          .borderRadius! as BorderRadiusDirectional;
      expect(corners('a').bottomStart, const Radius.circular(16));
      expect(corners('b').bottomStart, const Radius.circular(4));
    });

    testWidgets('writes messages in 15 and ticks only one’s own', (tester) async {
      final chat = _Chat();
      await _pump(tester, chat, _chatScreen());
      await _deliver(tester, chat, [
        _message('theirs'),
        _message('read', mine: true, createdAt: _at(2)),
        _message('sent', mine: true, read: false, createdAt: _at(3)),
        _message('waiting', mine: true, read: false, pending: true, createdAt: _at(4)),
      ]);

      expect(tester.widget<Text>(find.text('message theirs')).style!.fontSize, 15);
      expect(_tick(_en.chatReadTick), findsOneWidget);
      expect(_tick(_en.chatSentTick), findsOneWidget);
      expect(_tick(_en.chatSending), findsOneWidget);
      expect(find.byIcon(Icons.done_all_rounded), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
    });

    testWidgets('the message box takes several lines', (tester) async {
      final chat = _Chat();
      await _pump(tester, chat, _chatScreen());
      await _deliver(tester, chat, const []);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.minLines, 1);
      expect(field.maxLines, 5);
      expect(field.textInputAction, TextInputAction.newline);

      final oneLine = tester.getSize(find.byType(TextField)).height;
      await tester.enterText(find.byType(TextField), 'First line\nSecond line\nThird line');
      await tester.pump();
      expect(tester.getSize(find.byType(TextField)).height, greaterThan(oneLine));

      await tester.tap(find.byTooltip('Send'));
      await tester.pump();
      expect(chat.attempts.single.message.text, 'First line\nSecond line\nThird line');
    });
  });

  group('a new message', () {
    /// How far the bubble of [text] has faded in; null when it was not brought in at all.
    double? opacity(WidgetTester tester, String text) {
      final fade = find.descendant(
          of: find.ancestor(of: find.text(text), matching: find.byType(ArrivingMessage)),
          matching: find.byType(FadeTransition));
      return fade.evaluate().isEmpty ? null : tester.widget<FadeTransition>(fade.first).opacity.value;
    }

    /// Answers the newest query and draws its first frame.
    Future<void> arrive(WidgetTester tester, _Chat chat, List<ChatMessage> messages) async {
      chat.queries.last.controller.add(messages);
      // One turn for the answer to be heard, the next to draw it.
      await tester.pump();
      await tester.pump();
    }

    final history = [for (var i = 0; i < 30; i++) _message('$i', createdAt: _at(i))];

    testWidgets('animates in, and what was there does not', (tester) async {
      final chat = _Chat();
      await _pump(tester, chat, _chatScreen());
      await arrive(tester, chat, history);
      expect(find.byType(FadeTransition).evaluate().where((e) {
        return e.findAncestorWidgetOfExactType<ArrivingMessage>() != null;
      }), isEmpty);
      expect(opacity(tester, 'message 29'), isNull);

      await arrive(tester, chat, [...history, _message('new', createdAt: _at(40))]);
      expect(opacity(tester, 'message new'), 0);
      final start = tester.getTopLeft(find.text('message new'));
      await tester.pump(ArrivingMessage.duration ~/ 2);
      expect(opacity(tester, 'message new'), inExclusiveRange(0, 1));
      expect(opacity(tester, 'message 29'), isNull);
      await tester.pumpAndSettle();
      expect(opacity(tester, 'message new'), 1);
      expect(tester.getTopLeft(find.text('message new')).dy, lessThan(start.dy));

      // A rebuild, here with the next message, does not start it again.
      await arrive(tester, chat,
          [...history, _message('new', createdAt: _at(40)), _message('next', createdAt: _at(41))]);
      expect(opacity(tester, 'message next'), 0);
      expect(opacity(tester, 'message new'), 1);
      await tester.pumpAndSettle();

      // Scrolled out of sight and back, it is simply there.
      _position(tester).jumpTo(_position(tester).maxScrollExtent);
      await tester.pumpAndSettle();
      expect(find.text('message new'), findsNothing);
      _position(tester).jumpTo(0);
      await tester.pump();
      expect(opacity(tester, 'message new'), isNull);
    });

    testWidgets("animates in when it is one's own, once", (tester) async {
      final chat = _Chat();
      await _pump(tester, chat, _chatScreen());
      await arrive(tester, chat, const []);

      await tester.enterText(find.byType(TextField), 'Hello');
      await tester.tap(find.byTooltip('Send'));
      await tester.pump();
      expect(opacity(tester, 'Hello'), 0);
      await tester.pumpAndSettle();

      // The query's copy of it takes its place without coming in again.
      await arrive(tester, chat, [chat.attempts.single.message]);
      expect(opacity(tester, 'Hello'), 1);
      await _answer(tester, chat.attempts.single.answer);
      expect(opacity(tester, 'Hello'), 1);
    });

    testWidgets('does not animate with older messages or a history arriving', (tester) async {
      final chat = _Chat();
      await _pump(tester, chat, _chatScreen());
      // A first answer from an empty cache, then the conversation.
      await arrive(tester, chat, const []);
      final page = [for (var i = 0; i < PageSizes.thread; i++) _message('p$i', createdAt: _at(100 + i))];
      await arrive(tester, chat, page);
      expect(opacity(tester, 'message p${PageSizes.thread - 1}'), isNull);

      final button = find.text('Load older messages').hitTestable();
      await tester.scrollUntilVisible(button, 300, scrollable: find.byType(Scrollable).first);
      await tester.tap(button);
      await tester.pump();
      await arrive(tester, chat, [_message('older', createdAt: _at(99)), ...page]);
      await tester.scrollUntilVisible(find.text('message older'), 100, scrollable: find.byType(Scrollable).first);
      expect(opacity(tester, 'message older'), isNull);
    });

    testWidgets('is simply there when reduced motion is asked for', (tester) async {
      final chat = _Chat();
      await _pump(tester, chat, _chatScreen(), reducedMotion: true);
      await arrive(tester, chat, history);
      await arrive(tester, chat, [...history, _message('new', createdAt: _at(40))]);

      expect(find.text('message new'), findsOneWidget);
      expect(opacity(tester, 'message new'), isNull);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('sending', () {
    testWidgets('shows the message as sending until the server has it', (tester) async {
      final chat = _Chat();
      await _pump(tester, chat, _chatScreen());
      await _deliver(tester, chat, const []);

      await _type(tester, 'Is it still free?');

      expect(_composer(tester), isEmpty);
      expect(find.text('Is it still free?'), findsOneWidget);
      expect(_tick(_en.chatSending), findsOneWidget);

      // The query shows the same message while the write is pending, then confirmed: never twice.
      final sent = chat.attempts.single.message;
      expect(sent.id, isNotEmpty);
      await _deliver(tester, chat, [sent.copyWith(pending: true)]);
      expect(find.text('Is it still free?'), findsOneWidget);
      expect(_tick(_en.chatSending), findsOneWidget);

      await _deliver(tester, chat, [sent]);
      await _answer(tester, chat.attempts.single.answer);
      expect(find.text('Is it still free?'), findsOneWidget);
      expect(_tick(_en.chatSentTick), findsOneWidget);
    });

    testWidgets('a failed message keeps its text and is retried once, under the same id', (tester) async {
      final chat = _Chat();
      await _pump(tester, chat, _chatScreen());
      await _deliver(tester, chat, const []);
      await _type(tester, 'Can I visit on Sunday?');

      await _answer(tester, chat.attempts.single.answer, Exception('offline'));

      expect(find.text('Can I visit on Sunday?'), findsOneWidget);
      expect(find.text(_en.chatSendFailed), findsOneWidget);
      expect(_composer(tester), isEmpty);

      // Two taps before the screen has redrawn: still one attempt.
      await tester.tap(find.text('Retry'));
      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(chat.attempts, hasLength(2));
      expect(chat.attempts[1].message.id, chat.attempts[0].message.id);
      expect(chat.attempts[1].message.text, 'Can I visit on Sunday?');
      expect(find.text('Retry'), findsNothing);
      expect(find.text(_en.chatSendFailed), findsNothing);
      expect(_tick(_en.chatSending), findsOneWidget);

      await _deliver(tester, chat, [chat.attempts[1].message]);
      await _answer(tester, chat.attempts[1].answer);

      expect(find.text('Can I visit on Sunday?'), findsOneWidget);
      expect(_tick(_en.chatSentTick), findsOneWidget);
      expect(chat.attempts, hasLength(2));
    });

    testWidgets('a message the server turns out to have is not offered again', (tester) async {
      final chat = _Chat();
      await _pump(tester, chat, _chatScreen());
      await _deliver(tester, chat, const []);
      await _type(tester, 'Hello');
      await _answer(tester, chat.attempts.single.answer, _refused);
      expect(find.text('Retry'), findsOneWidget);

      await _deliver(tester, chat, [chat.attempts.single.message]);

      expect(find.text('Hello'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
      expect(find.text(_en.failureNotAccepted), findsNothing);
      expect(chat.attempts, hasLength(1));
    });

    testWidgets('a refused message shows as failed even while the query still holds it', (tester) async {
      final chat = _Chat();
      await _pump(tester, chat, _chatScreen());
      await _deliver(tester, chat, const []);
      await _type(tester, 'Hello');
      await _deliver(tester, chat, [chat.attempts.single.message.copyWith(pending: true)]);

      await _answer(tester, chat.attempts.single.answer, _refused);

      expect(find.text('Hello'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      // The server's copy goes away, as it does after a refusal: the message stays.
      await _deliver(tester, chat, const []);
      expect(find.text('Hello'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('a blocked or suspended student is told why, and can drop the message', (tester) async {
      final chat = _Chat();
      await _pump(tester, chat, _chatScreen());
      await _deliver(tester, chat, const []);
      await _type(tester, 'Hello');
      await _answer(tester, chat.attempts.single.answer, _refused);

      expect(find.text(_en.failureNotAccepted), findsOneWidget);
      expect(find.text(_en.failureReplyNotAccepted), findsNothing);

      await tester.tap(find.text('Delete'));
      await tester.pump();
      expect(find.text('Hello'), findsNothing);
      expect(find.text(_en.failureNotAccepted), findsNothing);
      expect(chat.attempts, hasLength(1));
    });

    testWidgets('a landlord is told to try again shortly, in Arabic too', (tester) async {
      final chat = _Chat();
      await _pump(tester, chat, _chatScreen(me: _landlord), me: _landlord, locale: const Locale('ar'));
      await _deliver(tester, chat, const []);
      await _type(tester, 'أهلاً', send: _ar.commonSend);
      await _answer(tester, chat.attempts.single.answer, _refused);

      expect(find.text(_ar.failureReplyNotAccepted), findsOneWidget);
      expect(find.text(_ar.commonRetry), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a message that fails after leaving the conversation is there on return', (tester) async {
      final chat = _Chat();
      final show = await _pump(tester, chat, _chatScreen());
      await _deliver(tester, chat, const []);
      await _type(tester, 'See you soon');
      await show(const Scaffold());

      await _answer(tester, chat.attempts.single.answer, _refused);
      await show(_chatScreen());
      await _deliver(tester, chat, const []);

      expect(find.text('See you soon'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    test('the outbox is emptied when the account changes', () async {
      final auth = _SwitchingAuth();
      final chat = _Chat();
      final services = fakeServices(auth: FakeAuthRepository(uid: 's1'));
      final session = SessionCubit(auth: auth, users: FakeUserRepository(profile: _student));
      final outbox = ChatOutboxCubit(
          session: session,
          actions: UniStayActions(UniStayServices(
            auth: services.auth,
            users: services.users,
            properties: services.properties,
            reviews: services.reviews,
            bookings: services.bookings,
            chat: chat,
            notifications: services.notifications,
            reports: services.reports,
            admin: services.admin,
            devices: services.devices,
            push: services.push,
          )));
      auth.users.add('s1');
      await pumpEventQueue();
      outbox.send(_student,
          threadId: _args().threadId,
          propertyId: 'p1',
          propertyTitle: 'Nile View Flat',
          receiverId: 'l1',
          receiverName: _landlord.name,
          text: 'Hello');
      await pumpEventQueue();
      expect(outbox.state, hasLength(1));

      auth.users.add(null);
      await pumpEventQueue();
      expect(outbox.state, isEmpty);
      // The late answer of the old account's message brings nothing back.
      chat.attempts.single.answer.completeError(_refused);
      await pumpEventQueue();
      expect(outbox.state, isEmpty);

      await outbox.close();
      await session.close();
      await auth.users.close();
    });
  });

  group('a long press', () {
    late List<String> copied;

    void mockClipboard(WidgetTester tester) {
      copied = [];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    }

    testWidgets('copies one’s own message', (tester) async {
      mockClipboard(tester);
      final chat = _Chat();
      await _pump(tester, chat, _chatScreen());
      await _deliver(tester, chat, [_message('mine', mine: true)]);

      await tester.longPress(find.text('message mine'));
      await tester.pump();

      expect(copied, ['message mine']);
      expect(find.text('Message copied'), findsOneWidget);
      expect(find.text('Report message'), findsNothing);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('offers to copy or report a received message', (tester) async {
      mockClipboard(tester);
      final chat = _Chat();
      final reports = _Reports();
      await _pump(tester, chat, _chatScreen(), reports: reports);
      await _deliver(tester, chat, [_message('theirs')]);

      await tester.longPress(find.text('message theirs'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy'));
      await tester.pumpAndSettle();
      expect(copied, ['message theirs']);
      expect(reports.submitted, isEmpty);
      await tester.pump(const Duration(seconds: 4));

      await tester.longPress(find.text('message theirs'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Report message'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spam or scam'));
      await tester.pumpAndSettle();
      expect(reports.submitted.single.messageId, 'theirs');
      expect(reports.submitted.single.reason, 'Spam or scam');
      await tester.pump(const Duration(seconds: 4));
    });
  });

  group('the cash and deposit warning', () {
    for (final (locale, asks, mentions) in [
      (const Locale('en'), 'Send me the deposit today.', 'The deposit is listed on the page.'),
      (const Locale('ar'), 'ابعت العربون النهارده', 'العربون مكتوب في صفحة الإعلان'),
    ]) {
      testWidgets('shows under a received request only (${locale.languageCode})', (tester) async {
        final l = lookupAppLocalizations(locale);
        final chat = _Chat();
        await _pump(tester, chat, _chatScreen(), locale: locale);

        await _deliver(tester, chat, [_message('a', text: mentions), _message('b', text: asks, mine: true)]);
        expect(find.text(l.chatMoneyWarning), findsNothing);

        await _deliver(tester, chat, [_message('c', text: asks, createdAt: _at(5))]);
        expect(find.text(l.chatMoneyWarning), findsOneWidget);
        expect(tester.getTopLeft(find.text(l.chatMoneyWarning)).dy,
            greaterThan(tester.getBottomLeft(find.text(asks)).dy));
      });
    }
  });

  group('the conversation list', () {
    ChatMessage from(String peer, String name, {required String text, bool mine = false, bool read = true}) =>
        ChatMessage(
          id: peer,
          threadId: ChatMessage.threadIdFor('p1', 's1', peer),
          propertyId: 'p1',
          propertyTitle: 'Nile View Flat',
          senderId: mine ? 's1' : peer,
          senderName: mine ? _student.name : name,
          receiverId: mine ? peer : 's1',
          receiverName: mine ? name : _student.name,
          text: text,
          createdAt: _at(1),
          read: read,
        );

    testWidgets('leads with the person, marks one’s own last message and bolds unread ones', (tester) async {
      final chat = _Chat(list: [
        from('l1', 'Karim Mansour', text: 'Come at\nfive', read: false),
        from('l2', 'Mona Adel', text: 'Thank you', mine: true, read: false),
      ]);
      await _pump(tester, chat, const MessagesScreen());
      await tester.pumpAndSettle();

      expect(find.text('You: Thank you'), findsOneWidget);
      expect(find.text('Come at five'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Karim Mansour')).dy,
          lessThan(tester.getTopLeft(find.text('Nile View Flat').first).dy));

      FontWeight? weight(String text) => tester.widget<Text>(find.text(text)).style!.fontWeight;
      expect(weight('Karim Mansour'), FontWeight.w800);
      expect(weight('Come at five'), FontWeight.w700);
      // One's own unanswered message is not unread to oneself.
      expect(weight('Mona Adel'), FontWeight.w600);
      expect(weight('You: Thank you'), FontWeight.w400);
    });

    testWidgets('says "You" in Arabic', (tester) async {
      final chat = _Chat(list: [from('l1', 'كريم', text: 'شكراً', mine: true)]);
      await _pump(tester, chat, const MessagesScreen(), locale: const Locale('ar'));
      await tester.pumpAndSettle();

      expect(find.text(_ar.chatYouPreview('شكراً')), findsOneWidget);
    });
  });

  group('on a narrow phone', () {
    const long = 'A very long message about the flat, the rent, the bills and the keys, in one breath '
        'without a stop, andonewordthatissolongitcannotpossiblyfitonasinglelineofthephone';

    for (final (locale, theme, name) in [
      (const Locale('en'), AppTheme.light, 'English, light'),
      (const Locale('ar'), AppTheme.dark, 'Arabic, dark'),
    ]) {
      testWidgets('nothing overflows with large text ($name)', (tester) async {
        final l = lookupAppLocalizations(locale);
        final chat = _Chat(list: [
          _message('x', text: long, mine: true, read: false),
        ]);
        final show =
            await _pump(tester, chat, _chatScreen(me: _landlord), me: _landlord, locale: locale, theme: theme, textScale: 2);
        // The landlord receives the student's messages here.
        await _deliver(tester, chat, [
          _message('a', text: long, mine: true),
          _message('b', text: 'Send me the deposit today. $long', mine: true, createdAt: _at(2)),
          _message('c', text: 'ok', createdAt: _at(3), pending: true, read: false),
        ]);
        await _type(tester, long, send: l.commonSend);
        await _answer(tester, chat.attempts.single.answer, _refused);
        await tester.enterText(find.byType(TextField), '$long\n$long');
        await tester.pump();

        expect(find.text(l.failureReplyNotAccepted), findsOneWidget);
        expect(tester.takeException(), isNull);
        // Up through the whole conversation, which builds every message.
        await tester.scrollUntilVisible(find.text(l.chatMoneyWarning), 200,
            scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first);
        await tester.drag(find.byType(ListView), const Offset(0, 2000));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await show(const MessagesScreen());
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}

/// An auth repository whose signed-in user the test changes.
class _SwitchingAuth extends FakeAuthRepository {
  final users = StreamController<String?>.broadcast();

  @override
  Stream<String?> authStateChanges() => users.stream;
}
