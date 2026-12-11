import '../enums.dart';
import '../models/booking.dart';

/// True when [bookings] already holds an active (pending or accepted), not-yet-past
/// request of [kind] for [propertyId]. [todayIso] is `yyyy-MM-dd`.
bool hasActiveRequest(Iterable<Booking> bookings, String propertyId, BookingKind kind, String todayIso) =>
    bookings.any((b) => b.propertyId == propertyId && b.kind == kind && b.isUpcoming(todayIso));
