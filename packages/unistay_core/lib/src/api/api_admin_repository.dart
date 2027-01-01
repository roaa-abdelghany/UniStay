import 'package:unistay_domain/unistay_domain.dart';

import 'api_client.dart';
import 'api_poll.dart';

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

  AppFailure _invalidStats() => const AppFailure(
        'The server returned invalid dashboard stats.',
        code: FailureCodes.somethingWrong,
      );

  Map<String, dynamic> _statsObject(Object? value) {
    if (value is! Map || value.keys.any((key) => key is! String)) {
      throw _invalidStats();
    }
    return Map<String, dynamic>.from(value);
  }

  int _statsCount(Map<String, dynamic> values, String key) {
    final value = values[key];
    if (value is! int || value < 0) throw _invalidStats();
    return value;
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
  Future<AdminOverviewStats> overviewStats() async {
    try {
      final response = _statsObject(await _requiredApi.get('/v1/admin/stats'));
      final users = _statsObject(response['users']);
      final listings = _statsObject(response['listings']);
      final bookingCounts = _statsObject(response['bookings']);
      final bookings = <BookingStatus, int>{};
      for (final entry in bookingCounts.entries) {
        BookingStatus? status;
        for (final candidate in BookingStatus.values) {
          if (candidate.label == entry.key) status = candidate;
        }
        if (status == null) throw _invalidStats();
        final value = entry.value;
        if (value is! int || value < 0) throw _invalidStats();
        bookings[status] = value;
      }
      return AdminOverviewStats(
        students: _statsCount(users, 'student'),
        landlords: _statsCount(users, 'landlord'),
        admins: _statsCount(users, 'admin'),
        suspended: _statsCount(users, 'suspended'),
        listings: _statsCount(listings, 'total'),
        hiddenListings: _statsCount(listings, 'hidden'),
        pausedListings: _statsCount(listings, 'paused'),
        featuredListings: _statsCount(listings, 'featured'),
        bookingsByStatus: bookings,
        openReports: _statsCount(response, 'openReports'),
        openTickets: _statsCount(response, 'openTickets'),
        answeredTickets: _statsCount(response, 'answeredTickets'),
      );
    } on ApiException catch (e) {
      throw e.toFailure();
    }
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
      pollStream(() async {
        try {
          final result = await _requiredApi.get('/v1/admin/verifications', query: {
            'limit': '$limit',
            if (status != null) 'status': status.value,
          });
          if (result is! List) throw _unavailable('Verification queue');
          return result.map((raw) {
            if (raw is! Map || raw['userId'] is! String) throw _unavailable('Verification queue');
            return Verification.fromMap(
              raw['userId'] as String,
              Map<String, dynamic>.from(raw),
            );
          }).toList();
        } on ApiException catch (e) {
          throw e.toFailure();
        }
      }, const Duration(seconds: 15));

  @override
  Future<Map<VerificationStatus, int>> verificationCounts() async {
    try {
      final result = _statsObject(await _requiredApi.get('/v1/admin/verifications/counts'));
      final counts = <VerificationStatus, int>{};
      for (final status in VerificationStatus.values.where((s) => s != VerificationStatus.none)) {
        final count = result[status.value] ?? 0;
        if (count is! int || count < 0) throw _unavailable('Verification counts');
        counts[status] = count;
      }
      return counts;
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  @override
  Stream<VerificationFlags?> watchVerificationFlags(String userId) =>
      pollStream(() async {
        try {
          final result = await _requiredApi.get(
            '/v1/admin/verifications/${Uri.encodeComponent(userId)}/flags',
          );
          if (result == null) return null;
          if (result is! Map || result['userId'] is! String) {
            throw _unavailable('Reused identity warnings');
          }
          return VerificationFlags.fromMap(
            result['userId'] as String,
            Map<String, dynamic>.from(result),
          );
        } on ApiException catch (e) {
          throw e.toFailure();
        }
      }, const Duration(seconds: 15));

  @override
  Future<void> setVerification(Verification verification,
      {required String adminId}) async {
    try {
      await _requiredApi.post(
        '/v1/admin/verifications/${Uri.encodeComponent(verification.userId)}/decision',
        {'status': verification.status.value, 'note': verification.note},
      );
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  @override
  Future<void> setVerificationEnforced(bool enforced,
      {required String adminId}) async {
    try {
      await _requiredApi.put('/v1/admin/verifications/enforcement', {'enforced': enforced});
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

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
      {required String adminId}) async {
    try {
      await _requiredApi.delete(
          '/v1/admin/bookings/${Uri.encodeComponent(booking.id)}');
    } on ApiException catch (e) {
      if (!e.notFound) throw e.toFailure();
    }
  }

  @override
  Stream<List<AdminLogEntry>> watchLog({int limit = 100}) =>
      Stream.error(_unavailable('Admin activity'));

  @override
  Future<void> log(AdminLogEntry entry) async =>
      throw _unavailable('Admin activity');
}
