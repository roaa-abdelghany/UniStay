import 'package:unistay_domain/unistay_domain.dart';

import 'api_client.dart';
import 'api_poll.dart';

/// Visit and move-in requests served by the UniStay API (`/v1/bookings`), for builds with the `bookings` area on.
///
/// The API gives a person all their requests (as student or as landlord, newest first, up to 500); the lists the
/// screens ask for are cut from that here. [fallback] is there for completeness; every method of the interface is
/// served by the API.
class ApiBookingRepository implements BookingRepository {
  ApiBookingRepository(this._api, this.fallback, {this.pollEvery = const Duration(seconds: 15)});

  final ApiClient _api;
  final BookingRepository fallback;
  final Duration pollEvery;

  Booking _parse(Object? json) {
    final m = Map<String, dynamic>.from(json as Map);
    return Booking.fromMap('${m['id']}', m);
  }

  Future<List<Booking>> _all() async {
    try {
      return ((await _api.get('/v1/bookings')) as List).map(_parse).toList();
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  Stream<List<Booking>> _watch(bool Function(Booking) keep, int limit, {int Function(Booking, Booking)? order}) =>
      pollStream(() async {
        final list = (await _all()).where(keep).toList()..sort(order ?? (a, b) => b.createdAt.compareTo(a.createdAt));
        return list.take(limit).toList();
      }, pollEvery);

  @override
  Stream<List<Booking>> watchForStudent(String studentId, {required int limit}) => _watch((b) => b.studentId == studentId, limit);

  @override
  Stream<List<Booking>> watchForLandlord(String landlordId, {required int limit}) => _watch((b) => b.landlordId == landlordId, limit);

  @override
  Stream<List<Booking>> watchPendingForLandlord(String landlordId, {required int limit}) =>
      _watch((b) => b.landlordId == landlordId && b.status == BookingStatus.pending, limit);

  @override
  Stream<List<Booking>> watchAcceptedAheadForLandlord(String landlordId, {required String fromDay, required int limit}) => _watch(
        (b) => b.landlordId == landlordId && b.status == BookingStatus.accepted && b.date.compareTo(fromDay) >= 0,
        limit,
        order: (a, b) => a.date.compareTo(b.date),
      );

  @override
  Future<List<Booking>> allForLandlord(String landlordId, {String? propertyId}) async =>
      (await _all()).where((b) => b.landlordId == landlordId && (propertyId == null || b.propertyId == propertyId)).toList();

  @override
  Future<String> create(Booking booking) async {
    try {
      final r = await _api.post('/v1/bookings', {
        'propertyId': booking.propertyId,
        'kind': booking.kind.value,
        'date': booking.date,
        'timeSlot': booking.timeSlot,
        if (booking.durationMonths != null) 'durationMonths': booking.durationMonths,
        'roomOption': booking.roomOption,
        'notes': booking.notes,
      }) as Map;
      return '${r['id']}';
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  @override
  Stream<Booking?> watchById(String bookingId) => pollStream(() async {
        try {
          return _parse(await _api.get('/v1/bookings/${Uri.encodeComponent(bookingId)}'));
        } on ApiException catch (e) {
          if (e.notFound) return null;
          throw e.toFailure();
        }
      }, pollEvery);

  @override
  Future<List<Booking>> pendingBetween(String studentId, String landlordId) async => (await _all())
      .where((b) => b.studentId == studentId && b.landlordId == landlordId && b.status == BookingStatus.pending)
      .toList();

  @override
  Future<void> updateStatus(String bookingId, BookingStatus status,
      {required String updatedBy, String? date, String? timeSlot, String? rejectReason, String? rejectNote}) async {
    // The API knows who is asking from the token. A student's move sends the new day or time (the request goes back to
    // waiting); cancel and reject send only the status, a rejection with its reason.
    final moves = status == BookingStatus.pending && (date != null || timeSlot != null);
    final body = <String, dynamic>{
      if (moves) ...{if (date != null) 'date': date, if (timeSlot != null) 'timeSlot': timeSlot} else 'status': status.label,
      if (status == BookingStatus.rejected && rejectReason != null && rejectReason.isNotEmpty) ...{
        'rejectReason': rejectReason,
        if (rejectNote != null && rejectNote.trim().isNotEmpty) 'rejectNote': rejectNote.trim(),
      },
    };
    try {
      await _api.patch('/v1/bookings/${Uri.encodeComponent(bookingId)}', body);
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }
}
