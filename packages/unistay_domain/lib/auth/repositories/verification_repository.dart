abstract interface class VerificationRepository {
  Future<void> submitStudentVerification(String userId);
  Future<void> submitLandlordVerification(String userId);
}
