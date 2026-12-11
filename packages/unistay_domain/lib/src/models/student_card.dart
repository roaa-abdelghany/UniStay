import 'json_utils.dart';

/// What a landlord a student has contacted may see of them (`studentCards/{uid}`, written by the
/// server only). It is all of it: the profile, with the email, phone, budget, preferences and
/// history, stays private.
class StudentCard {
  const StudentCard({
    required this.id,
    required this.name,
    this.avatarUrl,
    this.university = '',
    this.memberSince = 0,
    this.verified = false,
  });

  /// The student's uid.
  final String id;
  final String name;
  final String? avatarUrl;
  final String university;

  /// When the account was created, in milliseconds; 0 when unknown.
  final int memberSince;

  /// Whether an administrator has approved the account's verification.
  final bool verified;

  factory StudentCard.fromMap(String id, Map<String, dynamic> m) => StudentCard(
        id: id,
        name: readString(m['name']),
        avatarUrl: readStringOrNull(m['avatarUrl']),
        university: readString(m['university']),
        memberSince: readMillis(m['memberSince']),
        verified: readBool(m['verified']),
      );
}
