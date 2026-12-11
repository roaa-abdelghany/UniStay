import 'json_utils.dart';

/// A student who has sent a landlord a message or a booking (`contacts/{landlordId}__{studentId}`,
/// written by the server only). The listing's owner may message a student only when one exists.
/// It carries both profile names as the server last saw them, which a message to either of them
/// must use.
class ChatContact {
  const ChatContact({
    required this.landlordId,
    required this.studentId,
    required this.landlordName,
    required this.studentName,
    required this.createdAt,
  });

  final String landlordId;
  final String studentId;
  final String landlordName;
  final String studentName;
  final int createdAt;

  factory ChatContact.fromMap(Map<String, dynamic> m) => ChatContact(
        landlordId: readString(m['landlordId']),
        studentId: readString(m['studentId']),
        landlordName: readString(m['landlordName']),
        studentName: readString(m['studentName']),
        createdAt: readMillis(m['createdAt']),
      );
}
