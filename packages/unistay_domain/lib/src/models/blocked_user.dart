import 'json_utils.dart';

/// Someone the user blocked (`users/{uid}/blocked/{id}`). Neither can send the other messages or
/// booking requests, pending requests between them end, and the apps hide what the blocked account
/// sent and, in the student app, its listings.
class BlockedUser {
  const BlockedUser({required this.id, required this.name, required this.createdAt});

  /// The blocked account's uid.
  final String id;

  /// Their name when blocked, for the list of blocked people.
  final String name;
  final int createdAt;

  static const int maxNameLength = 100;

  Map<String, dynamic> toMap() => {
        'name': name.length > maxNameLength ? name.substring(0, maxNameLength) : name,
        'createdAt': createdAt,
      };

  factory BlockedUser.fromMap(String id, Map<String, dynamic> m) => BlockedUser(
        id: id,
        name: readString(m['name']),
        createdAt: readMillis(m['createdAt']),
      );
}
