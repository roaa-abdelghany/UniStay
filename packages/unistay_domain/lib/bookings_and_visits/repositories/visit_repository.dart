abstract interface class VisitRepository {
  Future<void> scheduleVisit(String propertyId, DateTime dateTime);
}
