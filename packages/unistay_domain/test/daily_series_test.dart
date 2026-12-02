// The daily figures: the Cairo date they are filed under, and the series a chart is drawn from.
import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

String _cairoDay(DateTime instant) => dayId(cairoDate(instant));

void main() {
  group('the date in Cairo', () {
    test('changes at 22:00 UTC in winter', () {
      expect(_cairoDay(DateTime.utc(2026, 11, 28, 21, 59, 59)), '20261128');
      expect(_cairoDay(DateTime.utc(2026, 11, 28, 22)), '20261129');
    });

    test('changes at 21:00 UTC in summer', () {
      expect(_cairoDay(DateTime.utc(2026, 7, 10, 20, 59, 59)), '20260710');
      expect(_cairoDay(DateTime.utc(2026, 7, 10, 21)), '20260711');
    });

    test('follows summer time from the last Friday of April to the last Thursday of October', () {
      // 2026: summer time starts at 00:00 on Friday 24 April and ends at 24:00 on Thursday 29 October.
      expect(_cairoDay(DateTime.utc(2026, 4, 23, 21, 30)), '20260423');
      expect(_cairoDay(DateTime.utc(2026, 4, 23, 22)), '20260424');
      expect(_cairoDay(DateTime.utc(2026, 4, 24, 21)), '20260425');
      expect(_cairoDay(DateTime.utc(2026, 10, 28, 21)), '20261029');
      expect(_cairoDay(DateTime.utc(2026, 10, 29, 20, 59)), '20261029');
      // Back in winter time: 21:00 UTC is 23:00 in Cairo.
      expect(_cairoDay(DateTime.utc(2026, 10, 29, 21, 30)), '20261029');
      expect(_cairoDay(DateTime.utc(2026, 10, 29, 22)), '20261030');
      expect(_cairoDay(DateTime.utc(2026, 10, 30, 21, 30)), '20261030');
    });

    test("does not depend on the zone the instant is given in", () {
      final instant = DateTime.utc(2026, 12, 31, 22, 30);
      expect(_cairoDay(instant), '20270101');
      expect(_cairoDay(instant.toLocal()), '20270101');
    });
  });

  test('the last days end today, oldest first, across months and years', () {
    expect(lastDays(DateTime.utc(2027, 1, 2), 4).map(dayId),
        ['20261230', '20261231', '20270101', '20270102']);
    expect(lastDays(DateTime.utc(2026, 3, 1), 2).map(dayId), ['20260228', '20260301']);
    for (final n in dailyRanges) {
      expect(lastDays(DateTime.utc(2026, 11, 30), n), hasLength(n));
    }
    expect(dailyRanges, [7, 30, 90]);
  });

  group('a series', () {
    final today = DateTime.utc(2026, 11, 30);
    List<int> of(List<DailyStats> series, DailyMetric m) => [for (final s in series) m.of(s)];

    test('has every day of the range, zero where nothing was recorded', () {
      final series = dailySeries(const [], today: today, days: 7);
      expect(series.map((s) => s.day), lastDays(today, 7).map(dayId));
      for (final m in DailyMetric.values) {
        expect(of(series, m), everyElement(0));
      }
    });

    test('adds up the listings day by day and leaves out other days', () {
      final series = dailySeries(
        const [
          DailyStats(day: '20261130', views: 3, saves: 1),
          DailyStats(day: '20261128', views: 5, requests: 2, accepted: 1),
          // Another listing, on a day the first one has too.
          DailyStats(day: '20261130', views: 4, requests: 1),
          // Before the range, and after it.
          DailyStats(day: '20261123', views: 100),
          DailyStats(day: '20261201', views: 100),
        ],
        today: today,
        days: 7,
      );
      expect(of(series, DailyMetric.views), [0, 0, 0, 0, 5, 0, 7]);
      expect(of(series, DailyMetric.saves), [0, 0, 0, 0, 0, 0, 1]);
      expect(of(series, DailyMetric.requests), [0, 0, 0, 0, 2, 0, 1]);
      expect(of(series, DailyMetric.accepted), [0, 0, 0, 0, 1, 0, 0]);
    });
  });

  test('a stored day is read with zero for what it lacks', () {
    final s = DailyStats.fromMap('20261130', {'landlordId': 'l', 'views': 2, 'accepted': 1});
    expect([s.day, s.views, s.saves, s.requests, s.accepted], ['20261130', 2, 0, 0, 1]);
  });
}
