import '../enums.dart';
import 'booking.dart';
import 'json_utils.dart';

/// An inbox entry. Only Cloud Functions write these: the client reads, marks read and deletes.
///
/// [code] and [args] drive the localized text (`notificationText` in the app); [title] and
/// [body] are the English fallback stored by the server.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    required this.read,
    required this.createdAt,
    this.code,
    this.args = const {},
    this.bookingId,
  });

  final String id;
  final String title;
  final String body;
  final NotificationType type;
  final bool read;
  final int createdAt;

  /// Message code such as `booking_status` or `welcome`; `null` for older documents.
  final String? code;

  /// Placeholder values for [code], e.g. `{'property': 'Sunrise', 'status': 'Accepted'}`.
  final Map<String, String> args;
  final String? bookingId;

  /// Whether this is about a visit or a booking request: what [bookingId]'s booking is, when it is
  /// among [bookings]. Otherwise what the entry itself tells: its type, or the time it names (only
  /// a visit has a time of day). A booking request when it tells neither.
  BookingKind bookingKind(Iterable<Booking> bookings) {
    for (final b in bookings) {
      if (b.id == bookingId) return b.kind;
    }
    final time = args['time'] ?? '';
    final visit = type == NotificationType.visit || (time.isNotEmpty && time != Booking.moveInSlot);
    return visit ? BookingKind.visit : BookingKind.booking;
  }

  Map<String, dynamic> toMap() => {
        'title': title,
        'body': body,
        'type': type.value,
        'read': read,
        'createdAt': createdAt,
        if (code != null) 'code': code,
        'args': args,
        if (bookingId != null) 'bookingId': bookingId,
      };

  factory AppNotification.fromMap(String id, Map<String, dynamic> m) => AppNotification(
        id: id,
        title: readString(m['title']),
        body: readString(m['body']),
        type: NotificationType.fromValue(readStringOrNull(m['type'])),
        read: readBool(m['read']),
        createdAt: readMillis(m['createdAt']),
        code: readStringOrNull(m['code']),
        args: m['args'] is Map
            ? {
                for (final e in (m['args'] as Map).entries) '${e.key}': '${e.value}',
              }
            : const {},
        bookingId: readStringOrNull(m['bookingId']),
      );
}
