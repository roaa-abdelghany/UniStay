import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

/// An English title inside an Arabic sentence is isolated, to keep its punctuation in place.
const _sunriseInArabic = '\u2066Sunrise\u2069';

void main() {
  test('English copy fills the arguments from the message code', () {
    final copy = notificationText('visit_scheduled', {'property': 'Sunrise', 'date': '2026-12-01'}, 'en');
    expect(copy?.title, 'Visit scheduled');
    expect(copy?.body, 'Your visit to Sunrise is set for 12/1/2026.');
  });

  test('the date argument is shown in the style of the language, not as stored', () async {
    // Loads the Arabic date data, as the running app does.
    await GlobalMaterialLocalizations.delegate.load(const Locale('ar'));
    final ar = lookupAppLocalizations(const Locale('ar'));
    final copy = notificationText('booking_sent', {'property': 'Sunrise', 'date': '2026-12-01'}, 'ar');
    expect(copy?.body, contains(isoDateText(ar, '2026-12-01')));
    expect(copy?.body, isNot(contains('2026-12-01')));
  });

  test('Arabic copy is used for language ar', () {
    final copy = notificationText('booking_invalid', {'property': 'Sunrise', 'reason': 'full'}, 'ar');
    expect(copy?.title, 'تم إلغاء الحجز');
    expect(copy?.body, '$_sunriseInArabic: العقار محجوز بالكامل.');
  });

  test('a taken visit slot and a removed or hidden listing are worded in both languages', () {
    String body(String reason, String language) =>
        notificationText('booking_invalid', {'property': 'Sunrise', 'reason': reason}, language)!.body;

    expect(body('slot', 'en'), 'Sunrise: that visit time is already taken.');
    expect(body('slot', 'ar'), '$_sunriseInArabic: موعد الزيارة هذا محجوز بالفعل.');
    expect(body('removed', 'en'), 'Sunrise: the listing was removed.');
    expect(body('removed', 'ar'), '$_sunriseInArabic: تمت إزالة العقار.');
    expect(body('unavailable', 'en'), 'Sunrise: the listing is not available right now.');
    expect(body('unavailable', 'ar'), '$_sunriseInArabic: العقار غير متاح حالياً.');
  });

  test('a refused new conversation is worded in both languages', () {
    final en = notificationText('message_refused', const {'property': 'Garden Rooms'}, 'en');
    expect(en?.title, 'Message not sent');
    expect(en?.body, startsWith('Garden Rooms is not available'));
    final ar = notificationText('message_refused', const {'property': 'Garden Rooms'}, 'ar');
    expect(ar?.title, 'لم تُرسل الرسالة');
    expect(ar?.body, contains('Garden Rooms'));
  });

  test('the fridge alarm is worded in both languages', () {
    for (final language in ['en', 'ar']) {
      final alarm = notificationText('fridge_alarm', const {'name': 'Sara', 'item': 'Milk'}, language);
      expect(alarm?.body, allOf(contains('Sara'), contains('Milk')), reason: language);
      final verdict = notificationText('fridge_verdict', const {'item': 'Milk'}, language);
      expect(verdict?.body, contains('Milk'), reason: language);
    }
  });

  test('the task board is worded in both languages', () {
    for (final language in ['en', 'ar']) {
      for (final code in ['chore_check', 'chore_done', 'chore_refused']) {
        final text = notificationText(code, const {'task': 'Dishes', 'points': '10'}, language);
        expect(text?.body, contains('Dishes'), reason: '$code $language');
      }
    }
  });

  test('an expired approval is worded in both languages', () {
    final en = notificationText('verification_expired', const {}, 'en');
    expect(en?.title, 'Verification expired');
    expect(en?.body, contains('send new documents'));
    final ar = notificationText('verification_expired', const {}, 'ar');
    expect(ar?.title, 'انتهت صلاحية التوثيق');
    expect(ar?.body, contains('مستندات جديدة'));
  });

  test('a missing argument renders as empty text rather than the placeholder', () {
    final copy = notificationText('listing_published', const {}, 'en');
    expect(copy?.body, startsWith(' '));
    expect(copy?.body, isNot(contains('{')));
  });

  test('a booking notice without a listing title or student name says so', () {
    final copy = notificationText('new_booking_request', {'student': 'Seun'}, 'en');
    expect(copy?.body, 'Seun requested a listing from .');
    final unnamed = notificationText('new_booking_request', const {'property': 'Flat'}, 'en');
    expect(unnamed?.body, startsWith('A student requested Flat'));
  });

  test('a missing or unknown code returns null so the stored text is shown', () {
    expect(notificationText(null, const {}, 'en'), isNull);
    expect(notificationText('something_new', const {}, 'en'), isNull);
  });
}
