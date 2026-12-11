// A count over a live list is shown as a bare number only when it is exact.
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

void main() {
  const whole = LiveList<int>(items: [1, 2], loading: false);
  const paged = LiveList<int>(items: [1, 2], loading: false, hasMore: true);
  const starting = LiveList<int>();
  const nextPage = LiveList<int>(items: [1, 2]);
  const failed = LiveList<int>(items: [1], loading: false, error: 'unavailable');

  test('a list read whole gives the number', () {
    expect(liveCount(0, whole), '0');
    expect(liveCount(2, whole), '2');
  });

  test('with more pages, or the next one on its way, it is at least that many', () {
    expect(liveCount(0, paged), '0+');
    expect(liveCount(2, paged), '2+');
    expect(liveCount(2, nextPage), '2+');
  });

  test('before anything arrived and after a failure there is no number', () {
    expect(liveCount(0, starting), '…');
    expect(liveCount(1, failed), '–');
  });

  test('another list that is whole and holds every counted entry makes it exact', () {
    expect(liveCount(1, paged, also: whole), '1');
    expect(liveCount(1, failed, also: whole), '1');
    expect(liveCount(1, paged, also: paged), '1+');
    expect(liveCount(0, starting, also: paged), '…');
  });
}
