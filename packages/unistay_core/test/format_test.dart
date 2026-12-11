import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:unistay_core/unistay_core.dart';

void main() {
  test('formatRating always shows one decimal', () {
    expect(formatRating(4), '4.0');
    expect(formatRating(4.8), '4.8');
  });

  test('formatMessageTime shows the time for a message from the same day', () {
    final millis = DateTime(2026, 11, 28, 14, 35).millisecondsSinceEpoch;
    expect(formatMessageTime(millis, now: DateTime(2026, 11, 28, 9)), '02:35 PM');
  });

  test('formatMessageTime shows the date for a message from another day', () {
    final millis = DateTime(2026, 11, 28, 14, 35).millisecondsSinceEpoch;
    expect(formatMessageTime(millis, now: DateTime(2026, 11, 29, 9)), '11/28/2026');
  });

  group('isoDateText', () {
    final en = lookupAppLocalizations(const Locale('en'));
    final ar = lookupAppLocalizations(const Locale('ar'));

    setUpAll(() => initializeDateFormatting('ar'));

    test('shows a stored date in the same style as dateText', () {
      final millis = DateTime(2026, 12, 1, 12).millisecondsSinceEpoch;
      expect(isoDateText(en, '2026-12-01'), '12/1/2026');
      expect(isoDateText(en, '2026-12-01'), dateText(en, millis));
      expect(isoDateText(ar, '2026-12-01'), dateText(ar, millis));
      expect(isoDateText(ar, '2026-12-01'), isNot('2026-12-01'));
    });

    test('returns text that is not a real date unchanged', () {
      for (final input in ['', 'soon', '2026-12', '12/01/2026', '2026-13-01', '2026-02-30', '2026-12-00']) {
        expect(isoDateText(en, input), input);
      }
    });
  });
}
