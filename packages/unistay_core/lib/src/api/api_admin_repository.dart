import 'package:unistay_domain/unistay_domain.dart';

import 'api_client.dart';

/// Admin access and the supported moderation actions use the API only.
class ApiAdminRepository implements AdminRepository {
  ApiAdminRepository(this._api);

  final ApiClient? _api;

  AppFailure _unavailable(String feature) =>
      AppFailure('$feature is not available through the API yet.',
          code: FailureCodes.somethingWrong);

  ApiClient get _requiredApi {
    final api = _api;
    if (api == null) {
      throw const AppFailure(
          'UNISTAY_API_URL is required for administrator access.',
          code: FailureCodes.networkFailed);
    }
    return api;
  }

  AdminUser _parseUser(Object? value) {
    final data = Map<String, dynamic>.from(value as Map);
    final id = '${data['id']}';
    final suspended = data['suspended'] == true;
    return AdminUser(
      profile: UserProfile.fromMap(id, data),
      suspension: suspended
          ? Suspension(
              userId: id,
              reason: data['suspensionReason'] as String? ?? '',
              adminId: data['suspensionAdminId'] as String? ?? '',
              createdAt: data['suspendedAt'] as int? ?? 0,
            )
          : null,
    );
  }

  @override
  Future<bool> isAdmin(String uid) async {
    try {
      final result = await _requiredApi.get('/v1/me');
      if (result is! Map || result['id'] != uid || result['admin'] is! bool) {
        throw const AppFailure(
            'The server returned an invalid account response.',
            code: FailureCodes.somethingWrong);
      }
      return result['admin'] as bool;
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  @override
  Future<AdminCounts> counts() async => throw _unavailable('Dashboard totals');

  @override
  Future<AdminBreakdown> breakdown() async =>
      throw _unavailable('Dashboard breakdown');

  @override
  Future<List<AdminUser>> users({int limit = 500, String query = ''}) async {
    try {
      final result = await _requiredApi.get('/v1/admin/users', query: {
        'limit': '$limit',
        if (query.trim().isNotEmpty) 'q': query.trim(),
      });
      if (result is! List) throw _unavailable('User moderation');
      return result.map(_parseUser).toList();
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  @override
  Future<Map<String, String>> names(Iterable<String> ids) async =>
      throw _unavailable('User name lookup');

  @override
  Future<UserActivity> activityFor(AdminUser user) async =>
      throw _unavailable('User activity');

  @override
  Future<AdminUser?> user(String userId) async {
    try {
      return _parseUser(await _requiredApi
          .get('/v1/admin/users/${Uri.encodeComponent(userId)}'));
    } on ApiException catch (e) {
      if (e.notFound) return null;
      throw e.toFailure();
    }
  }

  @override
  Stream<List<Verification>> watchVerifications(
          {VerificationStatus? status, int limit = PageSizes.verifications}) =>
      Stream.error(_unavailable('Verification queue'));

  @override
  Future<Map<VerificationStatus, int>> verificationCounts() async =>
      throw _unavailable('Verification counts');

  @override
  Stream<VerificationFlags?> watchVerificationFlags(String userId) =>
      Stream.error(_unavailable('Reused identity warnings'));

  @override
  Future<void> setVerification(Verification verification,
          {required String adminId}) async =>
      throw _unavailable('Verification decisions');

  @override
  Future<void> setVerificationEnforced(bool enforced,
          {required String adminId}) async =>
      throw _unavailable('Verification enforcement');

  @override
  Future<void> suspend(String userId,
      {required String reason,
      required String adminId,
      String summary = ''}) async {
    try {
      await _requiredApi.post(
          '/v1/admin/users/${Uri.encodeComponent(userId)}/suspended',
          {'suspended': true, 'reason': reason});
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  @override
  Future<void> restore(String userId,
      {required String adminId, String summary = ''}) async {
    try {
      await _requiredApi.post(
          '/v1/admin/users/${Uri.encodeComponent(userId)}/suspended',
          {'suspended': false});
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  @override
  Future<List<Booking>> bookings({int limit = 200}) async =>
      throw _unavailable('Booking moderation');

  @override
  Future<void> setInspection(Property listing, Inspection? inspection,
      {required String adminId}) async {
    try {
      await _requiredApi.post(
          '/v1/admin/listings/${Uri.encodeComponent(listing.id)}/inspection', {
        'expected': {
          'title': listing.title,
          'address': listing.address,
          'university': listing.university,
          'lat': listing.lat,
          'lng': listing.lng,
        },
        'inspection': inspection == null
            ? null
            : {'date': inspection.date, 'note': inspection.note},
      });
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  @override
  Future<void> deleteBooking(Booking booking,
          {required String adminId}) async =>
      throw _unavailable('Booking moderation');

  @override
  Stream<List<AdminLogEntry>> watchLog({int limit = 100}) =>
      Stream.error(_unavailable('Admin activity'));

  @override
  Future<void> log(AdminLogEntry entry) async =>
      throw _unavailable('Admin activity');
}
