import '../enums.dart';
import 'booking.dart';
import 'property.dart';

/// What a tenancy agreement draft is filled with, taken from an accepted move-in booking and its
/// listing. Nothing of it is stored. What is not known is '' (or null), and left blank in the draft.
class TenancyTerms {
  const TenancyTerms({
    required this.studentName,
    required this.landlordName,
    required this.listingTitle,
    required this.address,
    required this.type,
    required this.monthlyRent,
    required this.deposit,
    required this.additionalCosts,
    required this.rules,
    required this.months,
    required this.startDate,
    required this.endDate,
  });

  /// Whether a draft is offered for [booking]: a move-in that was accepted.
  static bool offeredFor(Booking booking) => !booking.isVisit && booking.status == BookingStatus.accepted;

  /// The rent is the one the booking was made at; the deposit, costs, address and rules are the
  /// listing's as it is now ([listing] null once it is removed). [landlordName] falls back to the
  /// name on the listing.
  factory TenancyTerms.from(Booking booking, {Property? listing, String landlordName = ''}) => TenancyTerms(
        studentName: booking.studentName,
        landlordName: landlordName.trim().isNotEmpty ? landlordName : listing?.landlordName ?? '',
        listingTitle: booking.propertyTitle,
        address: listing?.address ?? '',
        type: listing?.type,
        monthlyRent: booking.propertyRent,
        deposit: listing?.deposit,
        additionalCosts: listing?.additionalCosts ?? '',
        rules: listing?.rules ?? const [],
        months: booking.durationMonths ?? Booking.defaultStayMonths,
        startDate: booking.date,
        endDate: booking.endDate,
      );

  final String studentName;
  final String landlordName;
  final String listingTitle;
  final String address;
  final PropertyType? type;
  final int monthlyRent;
  final int? deposit;
  final String additionalCosts;
  final List<String> rules;
  final int months;

  /// `yyyy-MM-dd`.
  final String startDate;
  final String endDate;
}
