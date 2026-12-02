/// What a student asks of the server to reach a landlord.
abstract class LandlordContactRepository {
  /// The email address of the landlord of [propertyId]: null while this account may not see it (it
  /// is shown after an accepted visit or move-in request), '' when the landlord has none. Throws
  /// when it cannot be asked.
  Future<String?> email(String propertyId);
}
