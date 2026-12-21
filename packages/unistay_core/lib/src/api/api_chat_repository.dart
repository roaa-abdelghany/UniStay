import 'package:unistay_domain/unistay_domain.dart';

import 'api_client.dart';
import 'api_poll.dart';

/// Messages, contacts and blocks served by the UniStay API, for builds with the `chat` area on.
///
/// The screens keep the thread ids they know (`propertyId__uidA__uidB`, uids sorted); the API names a
/// conversation `propertyId__studentId`. This class translates both ways, so nothing else changes. The API has no
/// push yet: lists look again every few seconds, which is why a message can show a moment after it is sent.
class ApiChatRepository implements ChatRepository {
  ApiChatRepository(
    this._api, {
    this.listEvery = const Duration(seconds: 10),
    this.threadEvery = const Duration(seconds: 4),
    this.blocksEvery = const Duration(seconds: 30),
  });

  final ApiClient _api;
  final Duration listEvery;
  final Duration threadEvery;
  final Duration blocksEvery;

  /// The API's id of each conversation the screens know, and what was last seen about the people and places.
  final _apiIds = <String, String>{};
  final _names = <String, String>{};
  final _titles = <String, String>{};

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  String _clientId(String propertyId, String me, String other) => ChatMessage.threadIdFor(propertyId, me, other);

  Future<List<Conversation>> _conversations(String me) => _guard(() async {
        final list = (await _api.get('/v1/threads')) as List;
        final out = <Conversation>[];
        for (final raw in list) {
          final m = Map<String, dynamic>.from(raw as Map);
          final propertyId = '${m['propertyId'] ?? ''}';
          final withId = '${m['withId'] ?? ''}';
          final id = _clientId(propertyId, me, withId);
          _apiIds[id] = '${m['id']}';
          _names[withId] = '${m['withName'] ?? ''}';
          _titles[propertyId] = '${m['propertyTitle'] ?? ''}';
          out.add(Conversation(
            id: id,
            participants: [me, withId],
            names: {withId: '${m['withName'] ?? ''}'},
            propertyId: propertyId,
            propertyTitle: '${m['propertyTitle'] ?? ''}',
            lastText: '${m['lastMessage'] ?? ''}',
            lastSenderId: '${m['lastSenderId'] ?? ''}',
            updatedAt: (m['lastAt'] as num?)?.toInt() ?? 0,
            unread: {me: (m['unread'] as num?)?.toInt() ?? 0},
          ));
        }
        return out..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      });

  /// The API's id for a conversation the screen names, or null when it has not started yet.
  Future<String?> _apiId(String me, String clientId) async {
    final known = _apiIds[clientId];
    if (known != null) return known;
    await _conversations(me);
    return _apiIds[clientId];
  }

  ChatMessage _message(Map<String, dynamic> m, String me, {String? clientId}) {
    final propertyId = '${m['propertyId'] ?? ''}';
    final senderId = '${m['senderId'] ?? ''}';
    final receiverId = '${m['receiverId'] ?? ''}';
    return ChatMessage(
      id: '${m['id']}',
      threadId: clientId ?? _clientId(propertyId, senderId, receiverId),
      propertyId: propertyId,
      propertyTitle: '${m['propertyTitle'] ?? _titles[propertyId] ?? ''}',
      senderId: senderId,
      senderName: '${m['senderName'] ?? _names[senderId] ?? ''}',
      receiverId: receiverId,
      receiverName: '${m['receiverName'] ?? _names[receiverId] ?? ''}',
      text: '${m['text'] ?? ''}',
      createdAt: (m['createdAt'] as num?)?.toInt() ?? 0,
      read: m['read'] == true,
    );
  }

  Future<List<ChatMessage>> _thread(String me, String clientId) async {
    final apiId = await _apiId(me, clientId);
    if (apiId == null) return const [];
    return _guard(() async {
      final list = (await _api.get('/v1/threads/${Uri.encodeComponent(apiId)}/messages')) as List;
      return [for (final raw in list) _message(Map<String, dynamic>.from(raw as Map), me, clientId: clientId)];
    });
  }

  @override
  Stream<List<Conversation>> watchConversations(String uid, {required int limit}) =>
      pollStream(() async => (await _conversations(uid)).take(limit).toList(), listEvery);

  @override
  Stream<List<ChatMessage>> watchThread(String uid, String threadId, {required int limit}) => pollStream(() async {
        final all = await _thread(uid, threadId);
        return all.length > limit ? all.sublist(all.length - limit) : all;
      }, threadEvery);

  @override
  Stream<List<ChatMessage>> watchUnread(String uid, {required int limit}) => pollStream(() => _guard(() async {
        final list = (await _api.get('/v1/messages/unread', query: {'limit': '$limit'})) as List;
        return [for (final raw in list) _message(Map<String, dynamic>.from(raw as Map), uid)];
      }), listEvery);

  @override
  Future<ChatContact?> contact({required String landlordId, required String studentId}) async {
    try {
      final m = Map<String, dynamic>.from(
        (await _api.get('/v1/contacts', query: {'landlordId': landlordId, 'studentId': studentId})) as Map,
      );
      return ChatContact.fromMap(m);
    } on ApiException catch (e) {
      if (e.notFound) return null;
      throw e.toFailure();
    }
  }

  @override
  Future<void> send(ChatMessage message) => _guard(() async {
        final r = await _api.post('/v1/messages', {
          'propertyId': message.propertyId,
          'receiverId': message.receiverId,
          'text': message.text,
          if (message.id.isNotEmpty) 'clientId': message.id,
        }) as Map;
        _apiIds[_clientId(message.propertyId, message.senderId, message.receiverId)] = '${r['threadId']}';
      });

  @override
  Future<void> markThreadRead(String threadId, String uid) async {
    // Reading a conversation marks it read for the reader.
    await _thread(uid, threadId);
  }

  @override
  Future<void> deleteMessage(String messageId) => _guard(() async {
        await _api.delete('/v1/admin/messages/${Uri.encodeComponent(messageId)}');
      });

  @override
  Stream<List<BlockedUser>> watchBlocked(String uid) => pollStream(() => _guard(() async {
        final list = (await _api.get('/v1/blocks')) as List;
        return [
          for (final raw in list)
            BlockedUser(
              id: '${(raw as Map)['userId']}',
              name: '${raw['name'] ?? ''}',
              createdAt: (raw['at'] as num?)?.toInt() ?? 0,
            ),
        ];
      }), blocksEvery);

  @override
  Future<void> block(String uid, BlockedUser other) => _guard(() async {
        await _api.put('/v1/blocks/${Uri.encodeComponent(other.id)}');
      });

  @override
  Future<void> unblock(String uid, String otherId) => _guard(() async {
        await _api.delete('/v1/blocks/${Uri.encodeComponent(otherId)}');
      });
}
