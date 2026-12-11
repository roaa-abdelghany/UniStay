import 'package:flutter/widgets.dart';
import 'package:unistay_core/unistay_core.dart';

const _bookingCodes = {
  'visit_scheduled',
  'booking_sent',
  'new_visit_request',
  'new_booking_request',
  'booking_status',
  'booking_invalid',
};

/// A notification's title and body in one language.
typedef NotificationCopy = ({String title, String body});

/// Localized title and body for an inbox entry from its message [code] and [args].
///
/// [languageCode] is `en` or `ar`. Returns `null` for a missing or unknown code, so the caller can show the
/// stored English title and body instead. The texts are the ARB messages (`notif...`).
NotificationCopy? notificationText(String? code, Map<String, String> args, String languageCode) {
  final ar = languageCode == 'ar';
  final l = lookupAppLocalizations(Locale(ar ? 'ar' : 'en'));
  String a(String key) => args[key] ?? '';
  // A name or a listing title keeps its own direction inside the sentence.
  String written(String key) => isolateUserText(a(key), ar ? TextDirection.rtl : TextDirection.ltr);
  // The booking date is stored as `yyyy-MM-dd` and shown like other dates.
  String date() => isoDateText(l, a('date'));
  // A booking notice without a listing title or student name (the record is gone) says so.
  if (_bookingCodes.contains(code)) {
    args = {
      ...args,
      if (a('property').isEmpty) 'property': l.notifUnnamedListing,
      if (a('student').isEmpty) 'student': l.notifUnnamedStudent,
    };
  }
  return switch (code) {
    'welcome' => (
        title: l.notifWelcomeTitle,
        body: l.notifWelcomeBody(written('name'), a('role')),
      ),
    'visit_scheduled' => (
        title: l.notifVisitScheduledTitle,
        body: l.notifVisitScheduledBody(date(), written('property')),
      ),
    'booking_sent' => (
        title: l.notifBookingSentTitle,
        body: l.notifBookingSentBody(date(), written('property')),
      ),
    'new_visit_request' => (
        title: l.notifNewVisitTitle,
        body: l.notifNewVisitBody(date(), written('property'), written('student'), a('time')),
      ),
    'new_booking_request' => (
        title: l.notifNewBookingTitle,
        body: l.notifNewBookingBody(date(), written('property'), written('student')),
      ),
    'booking_status' => (
        title: l.notifBookingStatusTitle,
        body: l.notifBookingStatusBody(
          date(),
          written('property'),
          ar ? _statusAr(l, a('status')) : a('status'),
          a('time'),
        ),
      ),
    'booking_invalid' => (
        title: l.notifBookingInvalidTitle,
        body: l.notifBookingInvalidBody(written('property'), _reason(l, a('reason'))),
      ),
    'listing_published' => (
        title: l.notifListingPublishedTitle,
        body: l.notifListingPublishedBody(written('property')),
      ),
    'listing_limit' => (
        title: l.notifListingLimitTitle,
        body: l.notifListingLimitBody(written('property')),
      ),
    'verification_expired' => (
        title: l.notifVerificationExpiredTitle,
        body: l.notifVerificationExpiredBody,
      ),
    'message_refused' => (
        title: l.notifMessageRefusedTitle,
        body: l.notifMessageRefusedBody(written('property')),
      ),
    'fridge_alarm' => (
        title: l.notifFridgeAlarmTitle,
        body: l.notifFridgeAlarmBody(written('item'), written('name')),
      ),
    'fridge_verdict' => (
        title: l.notifFridgeVerdictTitle,
        body: l.notifFridgeVerdictBody(written('item')),
      ),
    'chore_check' => (title: l.notifChoreCheckTitle, body: l.notifChoreCheckBody(written('task'))),
    'chore_done' => (title: l.notifChoreDoneTitle, body: l.notifChoreDoneBody(written('task'), a('points'))),
    'chore_refused' => (title: l.notifChoreRefusedTitle, body: l.notifChoreRefusedBody(written('task'))),
    _ => null,
  };
}

/// The stored booking status (English) in Arabic. Unknown values are shown as stored.
String _statusAr(AppLocalizations l, String status) => switch (status.toLowerCase()) {
      'pending' => l.bookingStatusPending,
      'accepted' => l.bookingStatusAccepted,
      'rejected' => l.bookingStatusRejected,
      'cancelled' => l.bookingStatusCancelled,
      _ => status,
    };

String _reason(AppLocalizations l, String reason) => switch (reason) {
      'past' => l.notifReasonPast,
      'full' => l.notifReasonFull,
      'duplicate' => l.notifReasonDuplicate,
      'slot' => l.notifReasonSlot,
      'removed' => l.notifReasonRemoved,
      'unavailable' => l.notifReasonUnavailable,
      _ => reason,
    };
