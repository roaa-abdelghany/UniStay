import 'json_utils.dart';

/// What happened to a listing on one Cairo day: `properties/{id}/dailyStats/{day}`, written only
/// by Cloud Functions.
class DailyStats {
  const DailyStats({
    required this.day,
    this.views = 0,
    this.saves = 0,
    this.requests = 0,
    this.accepted = 0,
  });

  factory DailyStats.fromMap(String day, Map<String, dynamic> m) => DailyStats(
        day: day,
        views: readInt(m['views']),
        saves: readInt(m['saves']),
        requests: readInt(m['requests']),
        accepted: readInt(m['accepted']),
      );

  /// `yyyyMMdd`, the document's id.
  final String day;

  /// Accounts that opened the listing for the first time.
  final int views;

  /// Students who saved it, each once a day, whether or not they kept it saved.
  final int saves;

  /// Booking and visit requests that passed their checks.
  final int requests;

  /// Requests accepted, each counted the first time.
  final int accepted;

  /// The figures of both, under this one's day.
  DailyStats operator +(DailyStats other) => DailyStats(
        day: day,
        views: views + other.views,
        saves: saves + other.saves,
        requests: requests + other.requests,
        accepted: accepted + other.accepted,
      );
}
