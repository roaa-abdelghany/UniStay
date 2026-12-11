import 'json_utils.dart';
import 'user_profile.dart';

/// What a ticket is about. [chat] is a conversation started with "Chat with support".
enum SupportCategory { chat, account, booking, listing, other }

/// Waiting for support, answered by support, or closed.
enum SupportStatus { open, answered, closed }

/// One matter a user has raised with support; its messages are a conversation.
class SupportTicket {
  const SupportTicket({
    required this.id,
    required this.userId,
    required this.userName,
    required this.role,
    required this.subject,
    this.category = SupportCategory.other,
    this.status = SupportStatus.open,
    this.createdAt = 0,
    this.updatedAt = 0,
    this.lastMessage = '',
    this.fromSupport = false,
    this.unread = false,
  });

  /// The longest subject, message, and preview of a message kept on the ticket.
  static const maxSubject = 120;
  static const maxText = 2000;
  static const maxPreview = 200;

  final String id;
  final String userId;
  final String userName;

  /// `student` or `landlord`.
  final String role;
  final String subject;
  final SupportCategory category;
  final SupportStatus status;
  final int createdAt;
  final int updatedAt;
  final String lastMessage;

  /// The latest message is support's.
  final bool fromSupport;

  /// Support has answered and the user has not opened the ticket since.
  final bool unread;

  factory SupportTicket.fromMap(String id, Map<String, dynamic> m) => SupportTicket(
        id: id,
        userId: readString(m['userId']),
        userName: readString(m['userName']),
        role: readString(m['role']),
        subject: readString(m['subject']),
        category: SupportCategory.values.asNameMap()[readString(m['category'])] ?? SupportCategory.other,
        status: SupportStatus.values.asNameMap()[readString(m['status'])] ?? SupportStatus.open,
        createdAt: m['createdAt'] is num ? (m['createdAt'] as num).toInt() : 0,
        updatedAt: m['updatedAt'] is num ? (m['updatedAt'] as num).toInt() : 0,
        lastMessage: readString(m['lastMessage']),
        fromSupport: m['fromSupport'] == true,
        unread: m['unread'] == true,
      );
}

class SupportMessage {
  const SupportMessage(
      {required this.id, required this.senderId, required this.fromSupport, required this.text, this.createdAt = 0});

  final String id;
  final String senderId;
  final bool fromSupport;
  final String text;
  final int createdAt;

  factory SupportMessage.fromMap(String id, Map<String, dynamic> m) => SupportMessage(
        id: id,
        senderId: readString(m['senderId']),
        fromSupport: m['fromSupport'] == true,
        text: readString(m['text']),
        createdAt: m['createdAt'] is num ? (m['createdAt'] as num).toInt() : 0,
      );
}

/// Tickets and their conversations. Writes throw when the server refuses them.
abstract class SupportRepository {
  /// The newest tickets of [uid], the latest activity first.
  Stream<List<SupportTicket>> watchMine(String uid);

  /// Everyone's newest tickets, for administrators.
  Stream<List<SupportTicket>> watchAll();

  Stream<SupportTicket?> watch(String ticketId);

  /// The ticket's messages, oldest first.
  Stream<List<SupportMessage>> watchMessages(String ticketId);

  /// Opens a ticket of [me] with its first message and returns its id.
  Future<String> open(
      {required UserProfile me, required SupportCategory category, required String subject, required String text});

  /// Adds a message: the user's reopens the ticket, support's marks it answered.
  Future<void> send(String ticketId, {required String senderId, required String text, required bool fromSupport});

  Future<void> setClosed(String ticketId, bool closed);

  /// The user has seen support's answer.
  Future<void> markRead(String ticketId);
}
