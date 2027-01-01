// Chat and saved places served by the UniStay API: thread ids translated both ways, what is asked, how lists are cut.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

import 'fakes.dart';

http.Response _ok(Object body, [int s = 200]) => http.Response(jsonEncode(body), s, headers: {'content-type': 'application/json'});
http.Response _err(int s, String code, String m) => _ok({'error': {'code': code, 'message': m}}, s);

Map<String, dynamic> _thread({String property = 'p1', String student = 's1', String withId = 'l1', int at = 5, int unread = 0}) => {
      'id': '${property}__$student', 'propertyId': property, 'propertyTitle': 'Sunny room', 'withId': withId, 'withName': 'Omar',
      'lastMessage': 'Hi', 'lastAt': at, 'lastSenderId': student, 'unread': unread,
    };

Map<String, dynamic> _msg(String id, {String from = 's1', String to = 'l1', int at = 1, bool read = true}) => {
      'id': id, 'threadId': 'p1__s1', 'propertyId': 'p1', 'senderId': from, 'receiverId': to, 'text': 'text $id', 'createdAt': at, 'read': read,
    };

void main() {
  late List<http.Request> seen;
  late http.Response Function(http.Request) answer;
  late ApiClient api;
  const fast = Duration(milliseconds: 30);

  setUp(() {
    seen = [];
    answer = (_) => _ok([]);
    api = ApiClient(baseUrl: 'https://a.test', token: () async => 't', client: MockClient((r) async {
      seen.add(r);
      return answer(r);
    }));
  });

  group('ApiChatRepository', () {
    late ApiChatRepository repo;
    setUp(() => repo = ApiChatRepository(api, listEvery: fast, threadEvery: fast, blocksEvery: fast));

    test('the list shows the screens\' own thread ids, newest first, cut to the limit', () async {
      answer = (_) => _ok([_thread(property: 'p1', at: 1), _thread(property: 'p2', at: 9, unread: 2)]);
      final list = await repo.watchConversations('s1', limit: 5).first;
      expect(list.map((c) => c.id), [ChatMessage.threadIdFor('p2', 's1', 'l1'), ChatMessage.threadIdFor('p1', 's1', 'l1')]);
      expect(list.first.peerId('s1'), 'l1');
      expect(list.first.nameOf('l1'), 'Omar');
      expect(list.first.unreadFor('s1'), 2);
      expect(list.first.lastSenderId, 's1');
      expect((await repo.watchConversations('s1', limit: 1).first).length, 1);
    });

    test('a thread is read by its own id, mapped to the API\'s, oldest first and cut to the limit', () async {
      answer = (r) => r.url.path == '/v1/threads' ? _ok([_thread()]) : _ok([_msg('a', at: 1), _msg('b', at: 2, from: 'l1', to: 's1'), _msg('c', at: 3)]);
      final id = ChatMessage.threadIdFor('p1', 's1', 'l1');
      final msgs = await repo.watchThread('s1', id, limit: 2).first;
      expect(msgs.map((m) => m.id), ['b', 'c']);
      expect(msgs.first.threadId, id);
      expect(msgs.first.senderName, 'Omar');
      expect(msgs.first.propertyTitle, 'Sunny room');
      expect(seen.last.url.path, '/v1/threads/p1__s1/messages');
    });

    test('a conversation that has not started reads as empty and asks nothing more', () async {
      answer = (_) => _ok([]);
      final msgs = await repo.watchThread('s1', ChatMessage.threadIdFor('p1', 's1', 'l1'), limit: 10).first;
      expect(msgs, isEmpty);
      expect(seen.map((r) => r.url.path), ['/v1/threads']);
    });

    test('send posts the place, the person, the text and the app\'s own message id', () async {
      answer = (_) => _ok({'id': 'm1', 'threadId': 'p1__s1'}, 201);
      await repo.send(ChatMessage(
        id: 'x', threadId: ChatMessage.threadIdFor('p1', 's1', 'l1'), propertyId: 'p1', propertyTitle: 'Room', senderId: 's1',
        senderName: 'Sara', receiverId: 'l1', receiverName: 'Omar', text: 'Is it free?', createdAt: 1, read: false,
      ));
      expect(seen.single.method, 'POST');
      expect(seen.single.url.path, '/v1/messages');
      expect(jsonDecode(seen.single.body), {'propertyId': 'p1', 'receiverId': 'l1', 'text': 'Is it free?', 'clientId': 'x'});
    });

    test('a refusal becomes the failure the screen shows', () async {
      answer = (_) => _err(403, 'permission-denied', 'You cannot write to this person.');
      await expectLater(
        repo.send(const ChatMessage(id: '', threadId: 't', propertyId: 'p1', propertyTitle: '', senderId: 's1', senderName: '', receiverId: 'l1', receiverName: '', text: 'x', createdAt: 1, read: false)),
        throwsA(isA<AppFailure>()),
      );
    });

    test('the unread list is not a read: it asks the unread endpoint and builds the screens\' thread ids', () async {
      answer = (_) => _ok([
            {..._msg('u1', from: 'l1', to: 's1', read: false), 'senderName': 'Omar', 'receiverName': 'Sara', 'propertyTitle': 'Sunny room'},
          ]);
      final list = await repo.watchUnread('s1', limit: 50).first;
      expect(seen.single.url.path, '/v1/messages/unread');
      expect(seen.single.url.queryParameters['limit'], '50');
      expect(list.single.threadId, ChatMessage.threadIdFor('p1', 's1', 'l1'));
      expect(list.single.senderName, 'Omar');
      expect(list.single.read, isFalse);
    });

    test('markThreadRead reads the thread, which marks it read on the server', () async {
      answer = (r) => r.url.path == '/v1/threads' ? _ok([_thread()]) : _ok([_msg('a')]);
      await repo.markThreadRead(ChatMessage.threadIdFor('p1', 's1', 'l1'), 's1');
      expect(seen.last.url.path, '/v1/threads/p1__s1/messages');
    });

    test('contact: the record, or null when there is none', () async {
      answer = (_) => _ok({'landlordId': 'l1', 'studentId': 's1', 'landlordName': 'Omar', 'studentName': 'Sara', 'createdAt': 3});
      final c = await repo.contact(landlordId: 'l1', studentId: 's1');
      expect(c?.studentName, 'Sara');
      expect(seen.single.url.queryParameters, {'landlordId': 'l1', 'studentId': 's1'});
      answer = (_) => _err(404, 'not-found', 'No contact yet.');
      expect(await repo.contact(landlordId: 'l1', studentId: 's1'), isNull);
    });

    test('blocks: list, block, unblock', () async {
      answer = (_) => _ok([{'userId': 'x', 'name': 'Noor', 'at': 4}]);
      final list = await repo.watchBlocked('s1').first;
      expect((list.single.id, list.single.name, list.single.createdAt), ('x', 'Noor', 4));
      seen.clear();
      answer = (_) => _ok({'blocked': true});
      await repo.block('s1', const BlockedUser(id: 'x', name: 'Noor', createdAt: 1));
      await repo.unblock('s1', 'x');
      expect(seen.map((r) => '${r.method} ${r.url.path}'), ['PUT /v1/blocks/x', 'DELETE /v1/blocks/x']);
    });

    test('an administrator removes a message by its id', () async {
      answer = (_) => _ok({'status': 'deleted'});
      await repo.deleteMessage('m9');
      expect('${seen.single.method} ${seen.single.url.path}', 'DELETE /v1/admin/messages/m9');
    });
  });

  group('ApiUserRepository', () {
    UserProfile profile(List<String> favs) => UserProfile(
          id: 'u1', name: 'Sara', email: 's@x.test', role: UserRole.student, favorites: favs,
        );

    test('the profile carries the API\'s saved places in place of its own', () async {
      answer = (_) => _ok(['p2', 'p1']);
      final repo = ApiUserRepository(api, FakeUserRepository(profile: profile(['old'])), pollEvery: fast);
      final p = await repo.watchProfile('u1').firstWhere((p) => p?.favorites.contains('p2') ?? false);
      expect(p!.favorites, ['p2', 'p1']);
      expect(p.name, 'Sara');
    });

    test('if the saved places cannot be read the profile is still shown as it is', () async {
      answer = (_) => _err(500, 'internal', 'down');
      final repo = ApiUserRepository(api, FakeUserRepository(profile: profile(['old'])), pollEvery: fast);
      final p = await repo.watchProfile('u1').first;
      expect(p!.favorites, ['old']);
    });

    test('saving and removing go to the API and show at once', () async {
      var saved = <String>[];
      answer = (r) {
        if (r.method == 'GET') return _ok([for (final s in saved) s]);
        return _ok({'saved': r.method == 'PUT'});
      };
      final repo = ApiUserRepository(api, FakeUserRepository(profile: profile([])), pollEvery: const Duration(minutes: 5));
      final seenFavs = <List<String>>[];
      final sub = repo.watchProfile('u1').listen((p) => seenFavs.add(p!.favorites));
      await Future<void>.delayed(const Duration(milliseconds: 80));
      await repo.setFavorite('u1', 'p7', true);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(seenFavs.last, ['p7']);
      expect(seen.where((r) => r.method == 'PUT').single.url.path, '/v1/favourites/p7');
      await repo.setFavorite('u1', 'p7', false);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(seenFavs.last, isEmpty);
      expect(seen.where((r) => r.method == 'DELETE').single.url.path, '/v1/favourites/p7');
      await sub.cancel();
    });

    test('a refused save is the failure the screen shows', () async {
      answer = (_) => _err(404, 'not-found', 'That place is not available.');
      final repo = ApiUserRepository(api, FakeUserRepository(profile: profile([])), pollEvery: fast);
      await expectLater(repo.setFavorite('u1', 'gone', true), throwsA(isA<AppFailure>()));
    });
  });

  group('message reports and support through the API', () {
    test('a report names only the message and the reason; a second one is the known failure', () async {
      final repo = ApiReportRepository(api, FakeReportRepository(), pollEvery: fast);
      answer = (_) => _ok({'id': 'm1__u1'}, 201);
      const report = MessageReport(id: '', messageId: 'm1', reporterId: 'u1', senderId: 'u2', text: 't', reason: 'abuse', status: 'open', createdAt: 1);
      await repo.submitMessage(report);
      expect('${seen.single.method} ${seen.single.url.path}', 'POST /v1/messages/m1/report');
      expect(jsonDecode(seen.single.body), {'reason': 'abuse'});
      answer = (_) => _err(409, 'already-exists', 'You already reported this message.');
      await expectLater(repo.submitMessage(report), throwsA(isA<AppFailure>().having((f) => f.code, 'code', FailureCodes.messageAlreadyReported)));
    });

    test('the administrator lists and closes reports', () async {
      final repo = ApiReportRepository(api, FakeReportRepository(), pollEvery: fast);
      answer = (_) => _ok([{'id': 'm1__u1', 'messageId': 'm1', 'reporterId': 'u1', 'senderId': 'u2', 'text': 'rude', 'reason': 'abuse', 'status': 'open', 'createdAt': 3}]);
      expect((await repo.watchOpenMessages().first).single.text, 'rude');
      expect(seen.single.url.queryParameters['closed'], 'false');
      seen.clear();
      await repo.dismissMessage('m1__u1');
      expect('${seen.single.method} ${seen.single.url.path}', 'PATCH /v1/admin/message-reports/m1__u1');
      expect(jsonDecode(seen.single.body), {'status': 'dismissed'});
    });

    test('tickets: open, list, read with messages, answer, close', () async {
      final repo = ApiSupportRepository(api, listEvery: fast, threadEvery: fast);
      final ticket = {'id': 't1', 'userId': 'u1', 'userName': 'Sara', 'role': 'student', 'subject': 'Help', 'category': 'account', 'status': 'answered', 'createdAt': 1, 'updatedAt': 2, 'lastMessage': 'Done', 'fromSupport': true, 'unread': false};
      answer = (r) => r.method == 'POST' ? _ok({'id': 't1'}, 201) : r.url.path == '/v1/support/tickets' ? _ok([ticket])
          : _ok({'ticket': ticket, 'messages': [{'id': 'a', 'ticketId': 't1', 'senderId': 'u1', 'fromSupport': false, 'text': 'Help me', 'createdAt': 1}]});
      const me = UserProfile(id: 'u1', name: 'Sara', email: 's@x.test', role: UserRole.student);
      expect(await repo.open(me: me, category: SupportCategory.account, subject: 'Help', text: 'Help me'), 't1');
      expect(jsonDecode(seen.single.body), {'category': 'account', 'subject': 'Help', 'text': 'Help me'});
      expect((await repo.watchMine('u1').first).single.status, SupportStatus.answered);
      expect((await repo.watch('t1').first)!.subject, 'Help');
      expect((await repo.watchMessages('t1').first).single.text, 'Help me');
      seen.clear();
      await repo.send('t1', senderId: 'u1', text: 'More', fromSupport: false);
      await repo.setClosed('t1', true);
      expect(seen.map((r) => '${r.method} ${r.url.path}'), ['POST /v1/support/tickets/t1/messages', 'PATCH /v1/support/tickets/t1']);
    });

    test('support staff use the API inbox, reply and status routes', () async {
      final repo = ApiSupportRepository(api, listEvery: fast, threadEvery: fast);
      final ticket = {
        'id': 't1',
        'userId': 'u1',
        'userName': 'Sara',
        'role': 'student',
        'subject': 'Help',
        'category': 'account',
        'status': 'open',
        'createdAt': 1,
        'updatedAt': 2,
        'lastMessage': 'Help me',
        'fromSupport': false,
        'unread': false,
      };
      answer = (r) => r.url.path == '/v1/admin/support/tickets'
          ? _ok([ticket])
          : _ok({'ticket': ticket, 'messages': []});

      expect((await repo.watchAll().first).single.id, 't1');
      expect(seen.single.url.path, '/v1/admin/support/tickets');
      seen.clear();

      await repo.send('t1', senderId: 'admin-1', text: 'We can help.', fromSupport: true);
      await repo.setClosed('t1', true);

      expect(
        seen.map((r) => '${r.method} ${r.url.path}'),
        [
          'POST /v1/support/tickets/t1/messages',
          'PATCH /v1/support/tickets/t1',
        ],
      );
      expect(jsonDecode(seen.first.body), {'text': 'We can help.'});
      expect(jsonDecode(seen.last.body), {'status': 'closed'});
    });

    test('a ticket that is not there reads as none', () async {
      answer = (_) => _err(404, 'not-found', 'No such ticket.');
      final repo = ApiSupportRepository(api, threadEvery: fast);
      expect(await repo.watch('x').first, isNull);
    });
  });

  test('the new areas are named for the build flags', () {
    final c = ApiConfig.parse('https://a.test', 'chat, Favourites');
    expect(c.uses(ApiConfig.chat), isTrue);
    expect(c.uses(ApiConfig.favourites), isTrue);
    expect(c.uses(ApiConfig.listings), isFalse);
  });
}
