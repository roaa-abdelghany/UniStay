import 'package:unistay_domain/unistay_domain.dart';

import 'api_client.dart';
import 'api_poll.dart';

/// Reports served by the API. Firestore only accepts a report about something it holds, so each kind follows the area
/// its subject lives in: [messages] (`chat`), [reviews], [bookings] and [listings]. The rest stays with [fallback].
class ApiReportRepository implements ReportRepository {
  ApiReportRepository(this._api, this.fallback,
      {this.messages = true,
      this.reviews = false,
      this.bookings = false,
      this.listings = false,
      this.pollEvery = const Duration(seconds: 30)});

  final ApiClient _api;
  final ReportRepository fallback;
  final bool messages;
  final bool reviews;
  final bool bookings;
  final bool listings;
  final Duration pollEvery;

  Stream<List<T>> _read<T>(String path, Map<String, String> query, T Function(String, Map<String, dynamic>) parse, int limit) =>
      pollStream(() async {
        try {
          final list = (await _api.get(path, query: query)) as List;
          return [for (final raw in list.take(limit)) parse('${(raw as Map)['id']}', Map<String, dynamic>.from(raw))];
        } on ApiException catch (e) {
          throw e.toFailure();
        }
      }, pollEvery);

  Stream<List<T>> _of<T>(String kind, bool closed, int limit, T Function(String, Map<String, dynamic>) parse) =>
      _read('/v1/admin/$kind-reports', {'closed': '$closed', 'limit': '$limit'}, parse, limit);

  Future<void> _close(String kind, String reportId, String status) async {
    try {
      await _api.patch('/v1/admin/$kind-reports/${Uri.encodeComponent(reportId)}', {'status': status});
    } on ApiException catch (e) {
      // A report the server has removed with its subject needs nothing.
      if (!e.notFound) throw e.toFailure();
    }
  }

  Future<void> _file(String path, String reason, {required String again, required String alreadyCode}) async {
    try {
      await _api.post(path, {'reason': reason});
    } on ApiException catch (e) {
      if (e.code == 'already-exists') throw AppFailure(again, code: alreadyCode);
      throw const AppFailure('Could not send your report. Please try again.', code: FailureCodes.reportNotSent);
    }
  }

  // ---- listings ----

  @override
  Future<void> submit(Report report) => !listings
      ? fallback.submit(report)
      : _file('/v1/listings/${Uri.encodeComponent(report.propertyId)}/report', report.reason,
          again: 'You already reported this listing.', alreadyCode: FailureCodes.alreadyReported);

  @override
  Stream<List<Report>> watchOpen({int limit = PageSizes.reports}) => !listings
      ? fallback.watchOpen(limit: limit)
      : _read('/v1/admin/reports', const {'status': 'open'}, Report.fromMap, limit);

  @override
  Stream<List<Report>> watchResolved({int limit = PageSizes.resolvedReports}) => !listings
      ? fallback.watchResolved(limit: limit)
      : _read('/v1/admin/reports', const {'status': 'resolved'}, Report.fromMap, limit);

  @override
  Future<void> resolve(String reportId) async {
    if (!listings) return fallback.resolve(reportId);
    try {
      await _api.post('/v1/admin/reports/${Uri.encodeComponent(reportId)}', {'status': 'resolved'});
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  // ---- messages ----

  @override
  Future<void> submitMessage(MessageReport report) => !messages
      ? fallback.submitMessage(report)
      : _file('/v1/messages/${Uri.encodeComponent(report.messageId)}/report', report.reason,
          again: 'This message was already reported, or it cannot be reported now.',
          alreadyCode: FailureCodes.messageAlreadyReported);

  @override
  Stream<List<MessageReport>> watchOpenMessages({int limit = PageSizes.reports}) =>
      !messages ? fallback.watchOpenMessages(limit: limit) : _of('message', false, limit, MessageReport.fromMap);

  @override
  Stream<List<MessageReport>> watchClosedMessages({int limit = PageSizes.resolvedReports}) =>
      !messages ? fallback.watchClosedMessages(limit: limit) : _of('message', true, limit, MessageReport.fromMap);

  @override
  Future<void> resolveMessage(String reportId) => !messages ? fallback.resolveMessage(reportId) : _close('message', reportId, 'resolved');

  @override
  Future<void> dismissMessage(String reportId) => !messages ? fallback.dismissMessage(reportId) : _close('message', reportId, 'dismissed');

  // ---- reviews ----

  @override
  Future<void> submitReview(ReviewReport report) => !reviews
      ? fallback.submitReview(report)
      : _file('/v1/reviews/${Uri.encodeComponent(report.reviewId)}/report', report.reason,
          again: 'You already reported this review.', alreadyCode: FailureCodes.reviewAlreadyReported);

  @override
  Stream<List<ReviewReport>> watchOpenReviews({int limit = PageSizes.reports}) =>
      !reviews ? fallback.watchOpenReviews(limit: limit) : _of('review', false, limit, ReviewReport.fromMap);

  @override
  Stream<List<ReviewReport>> watchResolvedReviews({int limit = PageSizes.resolvedReports}) =>
      !reviews ? fallback.watchResolvedReviews(limit: limit) : _of('review', true, limit, ReviewReport.fromMap);

  @override
  Future<void> resolveReview(String reportId) => !reviews ? fallback.resolveReview(reportId) : _close('review', reportId, 'resolved');

  // ---- requests ----

  @override
  Future<void> submitBooking(BookingReport report) => !bookings
      ? fallback.submitBooking(report)
      : _file('/v1/bookings/${Uri.encodeComponent(report.bookingId)}/report', report.reason,
          again: 'You already reported this request.', alreadyCode: FailureCodes.bookingAlreadyReported);

  @override
  Stream<List<BookingReport>> watchOpenBookings({int limit = PageSizes.reports}) =>
      !bookings ? fallback.watchOpenBookings(limit: limit) : _of('booking', false, limit, BookingReport.fromMap);

  @override
  Stream<List<BookingReport>> watchClosedBookings({int limit = PageSizes.resolvedReports}) =>
      !bookings ? fallback.watchClosedBookings(limit: limit) : _of('booking', true, limit, BookingReport.fromMap);

  @override
  Future<void> resolveBooking(String reportId) => !bookings ? fallback.resolveBooking(reportId) : _close('booking', reportId, 'resolved');

  @override
  Future<void> dismissBooking(String reportId) => !bookings ? fallback.dismissBooking(reportId) : _close('booking', reportId, 'dismissed');
}
