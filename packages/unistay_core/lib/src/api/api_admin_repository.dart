import 'package:unistay_domain/unistay_domain.dart';

import '../firebase/firestore_repositories.dart';
import 'api_client.dart';

/// Checks admin access against the API identity store; other admin screens remain on their existing repository.
class ApiAdminRepository implements AdminRepository {
  ApiAdminRepository(this._api, {AdminRepository? fallback})
      : _fallback = fallback ?? FirestoreAdminRepository();

  final ApiClient? _api;
  final AdminRepository _fallback;

  @override
  Future<bool> isAdmin(String uid) async {
    final api = _api;
    if (api == null) {
      throw const AppFailure('UNISTAY_API_URL is required to check administrator access.',
          code: FailureCodes.networkFailed);
    }
    try {
      final result = await api.get('/v1/me');
      if (result is! Map || result['id'] != uid || result['admin'] is! bool) {
        throw const AppFailure('The server returned an invalid account response.',
            code: FailureCodes.somethingWrong);
      }
      return result['admin'] as bool;
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  @override
  Future<AdminCounts> counts() => _fallback.counts();

  @override
  Future<AdminBreakdown> breakdown() => _fallback.breakdown();

  @override
  Future<List<AdminUser>> users({int limit = 500}) => _fallback.users(limit: limit);

  @override
  Future<Map<String, String>> names(Iterable<String> ids) => _fallback.names(ids);

  @override
  Future<UserActivity> activityFor(AdminUser user) => _fallback.activityFor(user);

  @override
  Future<AdminUser?> user(String userId) => _fallback.user(userId);

  @override
  Stream<List<Verification>> watchVerifications({VerificationStatus? status, int limit = PageSizes.verifications}) =>
      _fallback.watchVerifications(status: status, limit: limit);

  @override
  Future<Map<VerificationStatus, int>> verificationCounts() => _fallback.verificationCounts();

  @override
  Stream<VerificationFlags?> watchVerificationFlags(String userId) => _fallback.watchVerificationFlags(userId);

  @override
  Future<void> setVerification(Verification verification, {required String adminId}) =>
      _fallback.setVerification(verification, adminId: adminId);

  @override
  Future<void> setVerificationEnforced(bool enforced, {required String adminId}) =>
      _fallback.setVerificationEnforced(enforced, adminId: adminId);

  @override
  Future<void> suspend(String userId,
          {required String reason, required String adminId, String summary = ''}) =>
      _fallback.suspend(userId, reason: reason, adminId: adminId, summary: summary);

  @override
  Future<void> restore(String userId, {required String adminId, String summary = ''}) =>
      _fallback.restore(userId, adminId: adminId, summary: summary);

  @override
  Future<List<Booking>> bookings({int limit = 200}) => _fallback.bookings(limit: limit);

  @override
  Future<void> setInspection(Property listing, Inspection? inspection, {required String adminId}) =>
      _fallback.setInspection(listing, inspection, adminId: adminId);

  @override
  Future<void> deleteBooking(Booking booking, {required String adminId}) =>
      _fallback.deleteBooking(booking, adminId: adminId);

  @override
  Stream<List<AdminLogEntry>> watchLog({int limit = 100}) => _fallback.watchLog(limit: limit);

  @override
  Future<void> log(AdminLogEntry entry) => _fallback.log(entry);
}
