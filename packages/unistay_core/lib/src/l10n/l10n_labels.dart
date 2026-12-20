/// Display text for values that are stored in English (Firestore and the domain enums).
///
/// Stored values never change; these functions only choose the words shown. An unknown value falls back to
/// its raw text, so a value written by a newer app still shows.
library;

import 'package:unistay_domain/unistay_domain.dart';

import '../utils/format.dart';
import 'app_localizations.dart';

extension UserRoleL10n on UserRole {
  String localized(AppLocalizations l) => switch (this) {
        UserRole.student => l.roleStudent,
        UserRole.landlord => l.roleLandlord,
      };
}

extension VerificationStatusL10n on VerificationStatus {
  String localized(AppLocalizations l) => switch (this) {
        VerificationStatus.none => l.adminVerificationNone,
        VerificationStatus.pending => l.adminVerificationPending,
        VerificationStatus.approved => l.adminVerificationApproved,
        VerificationStatus.resubmit => l.adminVerificationResubmit,
        VerificationStatus.rejected => l.adminVerificationRejected,
        VerificationStatus.revoked => l.adminVerificationRevoked,
        VerificationStatus.expired => l.adminVerificationExpired,
      };
}

extension VerificationDocumentKindL10n on VerificationDocumentKind {
  String localized(AppLocalizations l) => switch (this) {
        VerificationDocumentKind.enrolment => l.documentEnrolment,
        VerificationDocumentKind.studentId => l.documentStudentId,
        VerificationDocumentKind.nationalId => l.documentNationalId,
        VerificationDocumentKind.rightToRent => l.documentRightToRent,
      };
}

extension PropertyTypeL10n on PropertyType {
  String localized(AppLocalizations l) => switch (this) {
        PropertyType.apartment => l.propertyTypeApartment,
        PropertyType.privateRoom => l.propertyTypePrivateRoom,
        PropertyType.sharedRoom => l.propertyTypeSharedRoom,
        PropertyType.bed => l.propertyTypeBed,
      };
}

extension GenderPrefL10n on GenderPref {
  String localized(AppLocalizations l) => switch (this) {
        GenderPref.any => l.commonAny,
        GenderPref.male => l.genderMale,
        GenderPref.female => l.genderFemale,
      };
}

extension NearbyServiceTypeL10n on NearbyServiceType {
  String localized(AppLocalizations l) => switch (this) {
        NearbyServiceType.transport => l.nearbyTransport,
        NearbyServiceType.supermarket => l.nearbySupermarket,
        NearbyServiceType.pharmacy => l.nearbyPharmacy,
        NearbyServiceType.hospital => _ar(l) ? 'مستشفى' : 'Hospital',
        NearbyServiceType.restaurant => _ar(l) ? 'مطعم' : 'Restaurant',
        NearbyServiceType.cafe => _ar(l) ? 'كافيه' : 'Cafe',
        NearbyServiceType.bank => _ar(l) ? 'بنك / ATM' : 'Bank / ATM',
        NearbyServiceType.mosque => _ar(l) ? 'مسجد' : 'Mosque',
        NearbyServiceType.gym => _ar(l) ? 'جيم' : 'Gym',
        NearbyServiceType.laundry => _ar(l) ? 'مغسلة' : 'Laundry',
        NearbyServiceType.other => _ar(l) ? 'أخرى' : 'Other',
      };
}

extension AvailabilityStatusL10n on AvailabilityStatus {
  String localized(AppLocalizations l) => switch (this) {
        AvailabilityStatus.available => l.availabilityAvailable,
        AvailabilityStatus.fewLeft => l.availabilityFewLeft,
        AvailabilityStatus.fullyBooked => l.availabilityFullyBooked,
      };
}

extension BookingStatusL10n on BookingStatus {
  String localized(AppLocalizations l) => switch (this) {
        BookingStatus.pending => l.bookingStatusPending,
        BookingStatus.accepted => l.bookingStatusAccepted,
        BookingStatus.rejected => l.bookingStatusRejected,
        BookingStatus.cancelled => l.bookingStatusCancelled,
      };
}

extension SortByL10n on SortBy {
  String localized(AppLocalizations l) => switch (this) {
        SortBy.recommended => l.sortRecommended,
        SortBy.priceAsc => l.sortPriceAsc,
        SortBy.priceDesc => l.sortPriceDesc,
        SortBy.distance => l.sortDistance,
        SortBy.rating => l.sortRating,
        SortBy.newest => l.sortNewest,
      };
}

extension FurnishedFilterL10n on FurnishedFilter {
  String localized(AppLocalizations l) => switch (this) {
        FurnishedFilter.any => l.commonAny,
        FurnishedFilter.furnished => l.furnishedFurnished,
        FurnishedFilter.unfurnished => l.furnishedUnfurnished,
      };
}

/// Amenity label for a stored amenity id (`Wi-Fi`, `Air Conditioning`, ...). [short] gives the compact label
/// used on cards (`A/C`, `Washer`, ...).
String amenityLabel(AppLocalizations l, String id, {bool short = false}) {
  if (short) {
    return switch (id) {
      'Air Conditioning' => l.amenityShortAc,
      'Washing Machine' => l.amenityShortWasher,
      'Private Bathroom' => l.amenityShortPrivateBath,
      'Constant Electricity' => l.amenityShortPower,
      _ => amenityLabel(l, id),
    };
  }
  return switch (id) {
    'Wi-Fi' => l.amenityWifi,
    'Air Conditioning' => l.amenityAirConditioning,
    'Washing Machine' => l.amenityWashingMachine,
    'Private Bathroom' => l.amenityPrivateBathroom,
    'Constant Electricity' => l.amenityConstantElectricity,
    'Security' => l.amenitySecurity,
    'Parking' => l.amenityParking,
    'Furnished' => l.amenityFurnished,
    // What the landlord wrote themselves, or an extra facility that has an Arabic name.
    _ => _ar(l) ? (Catalog.extraAmenityArabic[id] ?? id) : id,
  };
}

/// University name as stored (`6th of October University`) in the current language.
String universityLabel(AppLocalizations l, String name) => switch (name) {
      'All Universities' => l.universityAll,
      'Cairo University, Giza' => l.universityCairo,
      '6th of October University' => l.universityOctober6,
      'MSA University, October' => l.universityMsa,
      'Ain Shams University' => l.universityAinShams,
      _ => _ar(l) ? (Catalog.arabicNameOf(name) ?? name) : name,
    };

/// The label of a university kind (`public`, `private`, `national`, `institute`) in the current language.
String universityKindLabel(AppLocalizations l, String kind) => switch (kind) {
      'public' => _ar(l) ? 'حكومية' : 'Public',
      'private' => _ar(l) ? 'خاصة' : 'Private',
      'national' => _ar(l) ? 'أهلية' : 'National',
      'institute' => _ar(l) ? 'معاهد' : 'Institutes',
      _ => kind,
    };

bool _ar(AppLocalizations l) => l.localeName.startsWith('ar');

/// A university's name without what follows its comma, for tight places.
String shortUniversityLabel(AppLocalizations l, String name) =>
    universityLabel(l, name).split(RegExp('[,،]')).first;

/// `about 10 min walk`, or null when [km] is too far for a walking time to be shown (see
/// `shownWalkingMinutes`).
String? walkingTimeText(AppLocalizations l, double km) {
  final minutes = shownWalkingMinutes(km);
  return minutes == null ? null : l.walkAbout(minutes);
}

/// `0.6 km · about 10 min walk`, or `0.6 km from MSA University · about 10 min walk` when [from]
/// names the campus. The walking time is an estimate, left out when it is too far to walk.
String distanceText(AppLocalizations l, double km, {String? from}) {
  final distance = from == null
      ? l.commonDistanceKm(formatKm(km))
      : l.distanceFromCampus(formatKm(km), shortUniversityLabel(l, from));
  return [distance, walkingTimeText(l, km)].nonNulls.join(' · ');
}

/// [distanceText] of [p]: from [campus] when one is given and the distance from it can be known,
/// otherwise from the listing's own campus. The campus is named whenever it is not the one the
/// reader would assume: another than the listing's, or the listing's when another was asked for.
String listingDistanceText(AppLocalizations l, Property p, {String? campus}) {
  if (campus == null) return distanceText(l, p.distanceKm);
  final km = p.distanceTo(campus);
  if (km == null) return distanceText(l, p.distanceKm, from: p.university);
  return distanceText(l, km, from: campus == p.university ? null : campus);
}

/// Visit time slot (`10:00 AM`) or the move-in slot, in the current language. The period word is localized.
String timeSlotLabel(AppLocalizations l, String slot) {
  if (slot == Booking.moveInSlot) return l.timeSlotMoveIn;
  if (slot.endsWith(' AM') || slot.endsWith(' PM')) {
    final period = slot.endsWith(' AM') ? l.timeAm : l.timePm;
    return '${slot.substring(0, slot.length - 2)}$period';
  }
  return slot;
}

/// Stay duration for its month count (4, 9 or 12). [label] is the stored English label, shown when unknown.
String stayDurationLabel(AppLocalizations l, int months, String label) => switch (months) {
      4 => l.stayDurationSemester,
      9 => l.stayDurationAcademicYear,
      12 => l.stayDurationFullYear,
      _ => label,
    };

/// Report reason as stored (the English text from the report form).
/// The words for the reason a landlord gave when rejecting a request ([Booking.rejectReasons]).
String rejectReasonLabel(AppLocalizations l, String reason) => switch (reason) {
      'full' => l.rejectReasonFull,
      'date' => l.rejectReasonDate,
      _ => l.rejectReasonOther,
    };

String reportReasonLabel(AppLocalizations l, String reason) => switch (reason) {
      'Misleading photos or details' => l.reportReasonMisleading,
      'Fake or scam listing' => l.reportReasonFakeListing,
      'Unresponsive or rude landlord' => l.reportReasonUnresponsive,
      'Incorrect price or availability' => l.reportReasonIncorrectPrice,
      'Abusive or offensive message' => l.messageReasonAbusive,
      'Spam or scam' => l.messageReasonSpam,
      'Harassment or threats' => l.messageReasonHarassment,
      'Abusive or offensive review' => l.reviewReasonAbusive,
      'False or misleading review' => l.reviewReasonFalse,
      'Abusive or offensive behaviour' => l.bookingReasonAbusive,
      'Did not show up' => l.bookingReasonNoShow,
      _ => reason,
    };

/// The heading over one day's entries: "Today", "Yesterday" or the date.
String dayText(AppLocalizations l, int millis, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final at = DateTime.fromMillisecondsSinceEpoch(millis);
  final day = DateTime(at.year, at.month, at.day);
  if (day == DateTime(n.year, n.month, n.day)) return l.commonToday;
  if (day == DateTime(n.year, n.month, n.day - 1)) return l.commonYesterday;
  return dateText(l, millis);
}

/// A landlord's typical reply time: "Usually replies within about 3 hours".
String replyTimeText(AppLocalizations l, ReplyTime time) => switch (time.span) {
      ReplySpan.hour => l.replyWithinHour,
      ReplySpan.hours => l.replyWithinHours(time.amount),
      ReplySpan.days => l.replyWithinDays(time.amount),
    };

/// A name as shown: an account that was deleted has an empty name, shown as "Deleted user".
String personNameText(AppLocalizations l, String name) => name.trim().isEmpty ? l.deletedUser : name;

/// Review category by its stored key (`Security`, `Cleanliness`, ...).
String reviewCategoryLabel(AppLocalizations l, String key) => switch (key) {
      'Security' => l.reviewCategorySecurity,
      'Cleanliness' => l.reviewCategoryCleanliness,
      'Electricity' => l.reviewCategoryElectricity,
      'Water' => l.reviewCategoryWater,
      'Landlord' => l.reviewCategoryLandlord,
      'Value' => l.reviewCategoryValue,
      _ => key,
    };

/// `02:35 PM` in the current language (`02:35 م` in Arabic).
String timeText(AppLocalizations l, int millis) => formatTime(millis, am: l.timeAm, pm: l.timePm);

/// Message or notification time in the current language: the time today, otherwise the date.
String messageTimeText(AppLocalizations l, int millis) =>
    formatMessageTime(millis, am: l.timeAm, pm: l.timePm, locale: l.localeName);

/// Stored review, booking or message date in the current language (`11/24/2026`, Arabic digits in Arabic).
String dateText(AppLocalizations l, int millis) => formatDate(millis, locale: l.localeName);

/// The date it is in Cairo at [millis], shown like [dateText] whatever the device's time zone: for
/// moments set by the Cairo calendar, such as the end of an approval.
String cairoDateText(AppLocalizations l, int millis) {
  final day = cairoDate(DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true));
  // Noon, so a daylight saving change at midnight cannot move the day.
  return dateText(l, DateTime(day.year, day.month, day.day, 12).millisecondsSinceEpoch);
}

final _isoDay = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// The label of an inspection badge: `Inspected 11/24/2026`.
String inspectedText(AppLocalizations l, Inspection inspection) =>
    l.badgeInspected(isoDateText(l, inspection.date));

/// A month in the current language (`November 2026`).
String monthYearText(AppLocalizations l, int millis) => formatMonthYear(millis, locale: l.localeName);

/// A stored booking date (`2026-12-01`) shown like [dateText]. Anything that is not a real `yyyy-MM-dd`
/// date is returned unchanged.
String isoDateText(AppLocalizations l, String iso) {
  final match = _isoDay.firstMatch(iso);
  if (match == null) return iso;
  final month = int.parse(match[2]!);
  final day = int.parse(match[3]!);
  // Noon, so a daylight saving change at midnight cannot move the day.
  final date = DateTime(int.parse(match[1]!), month, day, 12);
  // DateTime rolls 2026-02-30 over into March: that is not a date.
  if (date.month != month || date.day != day) return iso;
  return dateText(l, date.millisecondsSinceEpoch);
}

/// One reason behind a recommendation in the current language, e.g. `Fits your monthly budget`.
String recommendationReasonLabel(AppLocalizations l, RecommendationReason x) => switch (x.kind) {
      RecommendationReasonKind.budget => l.recReasonBudget,
      RecommendationReasonKind.nearUniversity => l.recReasonNearUniversity(universityLabel(l, x.university).split(',').first),
      RecommendationReasonKind.nearCampus => l.recReasonNearCampus(x.km),
      RecommendationReasonKind.recentSearch => l.recReasonRecentSearch,
      RecommendationReasonKind.similarSaved => l.recReasonSimilarSaved,
      RecommendationReasonKind.similarViewed => l.recReasonSimilarViewed,
      RecommendationReasonKind.preferredType => l.recReasonPreferredType,
      RecommendationReasonKind.topRated => l.recReasonTopRated(x.rating),
      RecommendationReasonKind.available => l.recReasonAvailable,
      RecommendationReasonKind.newListing => l.recReasonNew,
      RecommendationReasonKind.matchesFilters =>
        x.met >= x.total ? l.recReasonMatchesAllFilters : l.recReasonMatchesSomeFilters(x.met, x.total),
    };
