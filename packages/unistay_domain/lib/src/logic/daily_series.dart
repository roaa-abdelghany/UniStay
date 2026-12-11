/// The days of the daily figures, which follow the Cairo calendar, and their series for a chart.
library;

import '../models/daily_stats.dart';

/// The numbers of days a chart can cover.
const dailyRanges = [7, 30, 90];

/// The date in Cairo at [instant], as midnight UTC of that date (so that days can be counted).
///
/// Cairo is UTC+2, and UTC+3 in summer: from the start of the last Friday of April to the end of
/// the last Thursday of October. The Cloud Functions, which write the figures, use the time zone
/// database; this rule has to follow it.
DateTime cairoDate(DateTime instant) {
  final utc = instant.toUtc();
  // 00:00 in winter time, and 24:00 in summer time.
  final summerFrom = _lastWeekday(utc.year, DateTime.april, DateTime.friday).subtract(const Duration(hours: 2));
  final summerTo = _lastWeekday(utc.year, DateTime.october, DateTime.thursday).add(const Duration(hours: 21));
  final summer = !utc.isBefore(summerFrom) && utc.isBefore(summerTo);
  final cairo = utc.add(Duration(hours: summer ? 3 : 2));
  return DateTime.utc(cairo.year, cairo.month, cairo.day);
}

/// The instant (UTC) at which the Cairo day [date] begins; only its year, month and day are read.
DateTime cairoStartOf(DateTime date) {
  final day = DateTime.utc(date.year, date.month, date.day);
  // Midnight in summer time; in winter time that is still the day before.
  final summer = day.subtract(const Duration(hours: 3));
  return cairoDate(summer) == day ? summer : summer.add(const Duration(hours: 1));
}

DateTime _lastWeekday(int year, int month, int weekday) {
  final last = DateTime.utc(year, month + 1, 0);
  return DateTime.utc(year, month, last.day - (last.weekday - weekday) % 7);
}

/// A date as the id of its figures, `yyyyMMdd`.
String dayId(DateTime date) =>
    '${date.year}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}';

/// The [count] dates ending with [today], oldest first.
List<DateTime> lastDays(DateTime today, int count) =>
    [for (var back = count - 1; back >= 0; back--) DateTime.utc(today.year, today.month, today.day - back)];

/// The figures of each of the [days] dates ending with [today], oldest first: [stats] (of one
/// listing or of several) added up by day, with zeros where nothing was recorded. Days outside the
/// range are left out.
List<DailyStats> dailySeries(Iterable<DailyStats> stats, {required DateTime today, required int days}) {
  final byDay = <String, DailyStats>{};
  for (final s in stats) {
    final had = byDay[s.day];
    byDay[s.day] = had == null ? s : had + s;
  }
  return [
    for (final date in lastDays(today, days)) byDay[dayId(date)] ?? DailyStats(day: dayId(date)),
  ];
}

/// Which of the daily figures a chart shows.
enum DailyMetric {
  views,
  saves,
  requests,
  accepted;

  int of(DailyStats s) => switch (this) {
        DailyMetric.views => s.views,
        DailyMetric.saves => s.saves,
        DailyMetric.requests => s.requests,
        DailyMetric.accepted => s.accepted,
      };
}
