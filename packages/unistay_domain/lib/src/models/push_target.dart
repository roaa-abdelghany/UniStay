/// What a tapped push notification is about.
enum PushKind { message, booking, verification, listings, room, inbox }

/// Where a push notification leads: its [kind], the account it was sent to and, for a message or a
/// request, the id of the conversation or the booking.
///
/// An app builds its route from these ids only. A payload (or a link) never carries an address to
/// open, and an id that could be read as one is refused.
class PushTarget {
  const PushTarget({required this.kind, required this.uid, this.id = ''});

  final PushKind kind;

  /// The account the notification was sent to. Nothing is opened for any other.
  final String uid;

  /// The thread id of a [PushKind.message], the booking id of a [PushKind.booking]; otherwise empty.
  final String id;

  /// The route every app serves for a target (see [location]).
  static const path = '/open';

  static final RegExp _plainId = RegExp(r'^[A-Za-z0-9_-]{1,128}$');
  static final RegExp _threadId = RegExp(r'^[A-Za-z0-9_-]{1,400}$');

  /// The target in a push payload or in the query of [location]; null when it is not one.
  static PushTarget? fromData(Map<String, Object?> data) {
    final kind = PushKind.values.where((k) => k.name == data['kind']).firstOrNull;
    final uid = data['uid'];
    final id = data['id'] ?? '';
    if (kind == null || uid is! String || id is! String || !_plainId.hasMatch(uid)) return null;
    switch (kind) {
      case PushKind.message:
        // propertyId__uidA__uidB, one of the two being the receiver.
        final parts = id.split('__');
        if (!_threadId.hasMatch(id) || parts.length != 3 || parts.any((p) => p.isEmpty)) return null;
        if (parts[1] != uid && parts[2] != uid) return null;
      case PushKind.booking:
        if (!_plainId.hasMatch(id)) return null;
      case PushKind.verification || PushKind.listings || PushKind.room || PushKind.inbox:
        return PushTarget(kind: kind, uid: uid);
    }
    return PushTarget(kind: kind, uid: uid, id: id);
  }

  Map<String, String> toData() => {'kind': kind.name, 'uid': uid, if (id.isNotEmpty) 'id': id};

  /// The app route that opens this.
  String get location => Uri(path: path, queryParameters: toData()).toString();

  @override
  bool operator ==(Object other) =>
      other is PushTarget && other.kind == kind && other.uid == uid && other.id == id;

  @override
  int get hashCode => Object.hash(kind, uid, id);

  @override
  String toString() => location;
}
