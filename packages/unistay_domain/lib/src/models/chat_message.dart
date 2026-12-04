import 'dart:math';

import 'json_utils.dart';

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.threadId,
    required this.propertyId,
    required this.propertyTitle,
    required this.senderId,
    required this.senderName,
    required this.receiverId,
    required this.receiverName,
    required this.text,
    required this.createdAt,
    required this.read,
    this.pending = false,
  });

  final String id;
  final String threadId;
  final String propertyId;
  final String propertyTitle;
  final String senderId;
  final String senderName;
  final String receiverId;
  final String receiverName;
  final String text;
  final int createdAt;
  final bool read;

  /// Written on this device and not yet confirmed by the server. Never stored.
  final bool pending;

  static const int maxTextLength = 2000;

  /// A new random message id. The sender picks it, so that sending the same message again can never
  /// store it twice.
  static String newId() {
    const characters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final random = Random.secure();
    return List.generate(20, (_) => characters[random.nextInt(characters.length)]).join();
  }

  ChatMessage copyWith({int? createdAt, bool? pending}) => ChatMessage(
        id: id,
        threadId: threadId,
        propertyId: propertyId,
        propertyTitle: propertyTitle,
        senderId: senderId,
        senderName: senderName,
        receiverId: receiverId,
        receiverName: receiverName,
        text: text,
        createdAt: createdAt ?? this.createdAt,
        read: read,
        pending: pending ?? this.pending,
      );

  /// Thread ids are `propertyId__uidA__uidB` with the two uids sorted, so both
  /// participants derive the same id.
  static String threadIdFor(String propertyId, String a, String b) {
    final ids = [a, b]..sort();
    return '${propertyId}__${ids[0]}__${ids[1]}';
  }

  /// Returns `(propertyId, uidA, uidB)` for a thread id.
  static (String, String, String) parseThreadId(String threadId) {
    final parts = threadId.split('__');
    return (
      parts.isNotEmpty ? parts[0] : '',
      parts.length > 1 ? parts[1] : '',
      parts.length > 2 ? parts[2] : '',
    );
  }

  Map<String, dynamic> toMap() => {
        'threadId': threadId,
        'propertyId': propertyId,
        'propertyTitle': propertyTitle,
        'senderId': senderId,
        'senderName': senderName,
        'receiverId': receiverId,
        'receiverName': receiverName,
        'participants': [senderId, receiverId],
        'text': text,
        'createdAt': createdAt,
        'read': read,
      };

  factory ChatMessage.fromMap(String id, Map<String, dynamic> m) => ChatMessage(
        id: id,
        threadId: readString(m['threadId']),
        propertyId: readString(m['propertyId']),
        propertyTitle: readString(m['propertyTitle']),
        senderId: readString(m['senderId']),
        senderName: readString(m['senderName']),
        receiverId: readString(m['receiverId']),
        receiverName: readString(m['receiverName']),
        text: readString(m['text']),
        createdAt: readMillis(m['createdAt']),
        read: readBool(m['read']),
      );
}
