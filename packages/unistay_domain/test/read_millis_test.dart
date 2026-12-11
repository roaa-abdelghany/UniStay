import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// Stands in for a Firestore Timestamp: readMillis accepts anything with millisecondsSinceEpoch.
class _FakeTimestamp {
  const _FakeTimestamp(this.millisecondsSinceEpoch);
  final int millisecondsSinceEpoch;
}

/// readMillis is private to the models, so it is exercised through AppNotification.fromMap.
int _createdAt(Object? value) =>
    AppNotification.fromMap('n', {'createdAt': value}).createdAt;

void main() {
  group('readMillis (via AppNotification.createdAt)', () {
    test('passes a plausible millisecond value through unchanged', () {
      expect(_createdAt(1700000000000), 1700000000000);
      expect(_createdAt(1700000000000.0), 1700000000000);
    });

    test('reads a Timestamp-like value through its millisecondsSinceEpoch', () {
      expect(_createdAt(const _FakeTimestamp(1700000000000)), 1700000000000);
      expect(_createdAt(const _FakeTimestamp(-1)), 0);
    });

    test('reads missing, non-numeric, non-finite and negative values as 0', () {
      expect(_createdAt(null), 0);
      expect(_createdAt('1700000000000'), 0);
      expect(_createdAt(double.nan), 0);
      expect(_createdAt(double.infinity), 0);
      expect(_createdAt(double.negativeInfinity), 0);
      expect(_createdAt(-1), 0);
    });

    test('reads values after 2100-01-01 as 0, and the boundary itself as valid', () {
      expect(_createdAt(4102444800000), 4102444800000);
      expect(_createdAt(4102444800001), 0);
      expect(_createdAt(9e18), 0);
    });
  });
}
