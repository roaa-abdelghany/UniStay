import 'package:unistay_domain/unistay_domain.dart';

import 'api_client.dart';
import 'api_poll.dart';

/// Reports about chat messages, for builds with the `chat` area on: the messages live in the API, and Firestore only
/// accepts a report for a message it holds. Every other kind of report stays with [fallback].
class ApiReportRepository implements ReportRepository {
  ApiReportRepository(this._api, this.fallback, {this.pollEvery = const Duration(seconds: 30)});

  final ApiClient _api;
  final ReportRepository fallback;
  final Duration pollEvery;

  Stream<List<MessageReport>> _list(bool closed, int limit) => pollStream(() async {
        try {
          final list = (await _api.get('/v1/admin/message-reports', query: {'closed': '$closed', 'limit': '$limit'})) as List;
          return [for (final raw in list) MessageReport.fromMap('${(raw as Map)['id']}', Map<String, dynamic>.from(raw))];
        } on ApiException catch (e) {
          throw e.toFailure();
        }
      }, pollEvery);

  Future<void> _close(String reportId, String status) async {
    try {
      await _api.patch('/v1/admin/message-reports/${Uri.encodeComponent(reportId)}', {'status': status});
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  @override
  Future<void> submitMessage(MessageReport report) async {
    try {
      await _api.post('/v1/messages/${Uri.encodeComponent(report.messageId)}/report', {'reason': report.reason});
    } on ApiException catch (e) {
      if (e.code == 'already-exists') {
        throw const AppFailure('This message was already reported, or it cannot be reported now.',
            code: FailureCodes.messageAlreadyReported);
      }
      throw const AppFailure('Could not send your report. Please try again.', code: FailureCodes.reportNotSent);
    }
  }

  @override
  Stream<List<MessageReport>> watchOpenMessages({int limit = PageSizes.reports}) => _list(false, limit);

  @override
  Stream<List<MessageReport>> watchClosedMessages({int limit = PageSizes.resolvedReports}) => _list(true, limit);

  @override
  Future<void> resolveMessage(String reportId) => _close(reportId, 'resolved');

  @override
  Future<void> dismissMessage(String reportId) => _close(reportId, 'dismissed');

  @override
  Future<void> submit(Report report) => fallback.submit(report);

  @override
  Stream<List<Report>> watchOpen({int limit = PageSizes.reports}) => fallback.watchOpen(limit: limit);

  @override
  Stream<List<Report>> watchResolved({int limit = PageSizes.resolvedReports}) => fallback.watchResolved(limit: limit);

  @override
  Future<void> resolve(String reportId) => fallback.resolve(reportId);

  @override
  Future<void> submitReview(ReviewReport report) => fallback.submitReview(report);

  @override
  Stream<List<ReviewReport>> watchOpenReviews({int limit = PageSizes.reports}) => fallback.watchOpenReviews(limit: limit);

  @override
  Stream<List<ReviewReport>> watchResolvedReviews({int limit = PageSizes.resolvedReports}) => fallback.watchResolvedReviews(limit: limit);

  @override
  Future<void> resolveReview(String reportId) => fallback.resolveReview(reportId);

  @override
  Future<void> submitBooking(BookingReport report) => fallback.submitBooking(report);

  @override
  Stream<List<BookingReport>> watchOpenBookings({int limit = PageSizes.reports}) => fallback.watchOpenBookings(limit: limit);

  @override
  Stream<List<BookingReport>> watchClosedBookings({int limit = PageSizes.resolvedReports}) => fallback.watchClosedBookings(limit: limit);

  @override
  Future<void> resolveBooking(String reportId) => fallback.resolveBooking(reportId);

  @override
  Future<void> dismissBooking(String reportId) => fallback.dismissBooking(reportId);
}
