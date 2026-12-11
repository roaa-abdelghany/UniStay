import 'json_utils.dart';

/// A conversation in the Messages list (`conversations/{threadId}`, made from its messages and
/// written by the server only).
class Conversation {
  const Conversation({
    required this.id,
    required this.participants,
    required this.names,
    required this.propertyId,
    required this.propertyTitle,
    required this.lastText,
    required this.lastSenderId,
    required this.updatedAt,
    this.unread = const {},
    this.listingRemoved = false,
  });

  /// The thread id its messages carry.
  final String id;

  /// The two people's ids.
  final List<String> participants;

  /// Their names by id. Empty for a deleted account.
  final Map<String, String> names;

  final String propertyId;
  final String propertyTitle;

  /// The beginning of the newest message, who sent it and when.
  final String lastText;
  final String lastSenderId;
  final int updatedAt;

  /// How many messages each person has not read, by id.
  final Map<String, int> unread;

  /// The listing no longer exists, so nothing more can be sent.
  final bool listingRemoved;

  /// The other person, seen from [me].
  String peerId(String me) => participants.firstWhere((id) => id != me, orElse: () => '');

  String nameOf(String uid) => names[uid] ?? '';

  int unreadFor(String uid) => unread[uid] ?? 0;

  factory Conversation.fromMap(String id, Map<String, dynamic> m) {
    final names = m['names'];
    final unread = m['unread'];
    return Conversation(
      id: id,
      participants: readStringList(m['participants']),
      names: {
        if (names is Map)
          for (final e in names.entries) '${e.key}': readString(e.value),
      },
      propertyId: readString(m['propertyId']),
      propertyTitle: readString(m['propertyTitle']),
      lastText: readString(m['lastText']),
      lastSenderId: readString(m['lastSenderId']),
      updatedAt: readMillis(m['updatedAt']),
      unread: {
        if (unread is Map)
          for (final e in unread.entries) '${e.key}': readInt(e.value),
      },
      listingRemoved: readBool(m['listingRemoved']),
    );
  }
}
