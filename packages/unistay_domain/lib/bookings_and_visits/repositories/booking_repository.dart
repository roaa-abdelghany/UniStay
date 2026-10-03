abstract interface class BookingRepository {
  Future<void> requestBooking(String propertyId);
  Future<void> cancelBooking(String bookingId);
}
