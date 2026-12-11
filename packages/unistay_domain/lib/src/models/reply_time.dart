import 'json_utils.dart';

/// How a reply time is worded: within an hour, within about so many hours, or days.
enum ReplySpan { hour, hours, days }

/// `replyTimes/{landlordId}`: how long a landlord typically takes to answer students' messages and
/// requests, the middle value of their newest answers. Worked out and written by the server alone
/// (`functions/lib/reply-times.js`), only when there are [minimumSamples] answers or more.
class ReplyTime {
  const ReplyTime({required this.minutes, required this.count});

  /// `MIN_SAMPLES` in `functions/lib/reply-times.js`.
  static const minimumSamples = 5;

  final int minutes;

  /// How many answers it was worked out from.
  final int count;

  ReplySpan get span => minutes <= 60
      ? ReplySpan.hour
      : minutes <= 23 * 60
          ? ReplySpan.hours
          : ReplySpan.days;

  /// The hours or days of [span], rounded up, so that "within" holds; 1 for [ReplySpan.hour].
  int get amount => switch (span) {
        ReplySpan.hour => 1,
        ReplySpan.hours => (minutes / 60).ceil(),
        ReplySpan.days => (minutes / (24 * 60)).ceil(),
      };

  /// Null for a record with too little behind it, which is not shown.
  static ReplyTime? fromMap(Map<String, dynamic> m) {
    final minutes = readInt(m['minutes']);
    final count = readInt(m['count']);
    return minutes > 0 && count >= minimumSamples ? ReplyTime(minutes: minutes, count: count) : null;
  }
}
