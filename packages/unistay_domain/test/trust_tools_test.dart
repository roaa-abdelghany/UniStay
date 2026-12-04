import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

Property _listing(String id,
        {int rent = 3000,
        String area = 'Dokki',
        String university = 'Cairo University, Giza',
        PropertyType type = PropertyType.apartment,
        bool hidden = false}) =>
    Property.fromMap(id, {
      'title': id,
      'address': '12 Tahrir St',
      'area': area,
      'university': university,
      'monthlyRent': rent,
      'deposit': 2000,
      'type': type.label,
      'rules': ['No smoking'],
      'landlordName': 'On the listing',
      'hidden': hidden,
    });

Booking _booking({BookingKind kind = BookingKind.booking, BookingStatus status = BookingStatus.accepted, int? months}) =>
    Booking(
      id: 'b1',
      propertyId: 'p',
      propertyTitle: 'Nile View',
      propertyPhoto: '',
      propertyRent: 3500,
      studentId: 's',
      studentName: 'Sara',
      studentPhone: '',
      landlordId: 'l',
      kind: kind,
      date: '2027-01-31',
      timeSlot: Booking.moveInSlot,
      durationMonths: months,
      roomOption: '',
      notes: '',
      status: status,
      createdAt: 0,
    );

void main() {
  group('price guide', () {
    final subject = _listing('subject', rent: 3600);
    List<Property> rents(List<int> values, {String area = 'Dokki', String prefix = 'o'}) =>
        [for (final (i, r) in values.indexed) _listing('$prefix$i', rent: r, area: area)];

    test('needs at least five comparable listings, itself not counted', () {
      expect(PriceGuide.of(subject, [subject, ...rents([2000, 3000, 3000, 4000])]), isNull);
      final guide = PriceGuide.of(subject, [subject, ...rents([2000, 3000, 3000, 4000, 9000])])!;
      expect((guide.scope, guide.count, guide.typicalRent, guide.percent), (PriceScope.area, 5, 3000, 20));
      expect(guide.isTypical, isFalse);
    });

    test('takes the area first, and the university when the area has too few', () {
      final near = rents([3000, 3000, 3000, 3000]);
      final elsewhere = rents([4000, 4000], area: 'Maadi', prefix: 'm');
      final guide = PriceGuide.of(subject, [...near, ...elsewhere])!;
      expect((guide.scope, guide.count, guide.typicalRent), (PriceScope.university, 6, 3000));
      expect(PriceGuide.of(subject, [...near, ...rents([3000], prefix: 'n'), ...elsewhere])!.scope, PriceScope.area);
    });

    test('leaves out other types, hidden listings, rents of nothing and repeats', () {
      final four = rents([3000, 3000, 3000, 3000]);
      expect(
        PriceGuide.of(subject, [
          ...four,
          four.first,
          _listing('bed', type: PropertyType.bed),
          _listing('gone', hidden: true),
          _listing('free', rent: 0),
          _listing('far', area: 'Maadi', university: 'Ain Shams University'),
        ]),
        isNull,
      );
    });

    test('counts a small difference as typical, with the mean of the two middle rents', () {
      final guide = PriceGuide.of(subject, rents([3000, 3400, 3500, 3700, 3800, 4000]))!;
      expect((guide.typicalRent, guide.percent, guide.isTypical), (3600, 0, true));
    });
  });

  group('reply time', () {
    test('is shown only with enough answers', () {
      expect(ReplyTime.fromMap({'minutes': 30, 'count': 4}), isNull);
      expect(ReplyTime.fromMap({}), isNull);
      expect(ReplyTime.fromMap({'minutes': 30, 'count': 5})!.minutes, 30);
    });

    test('rounds up to an hour, hours or days', () {
      for (final (minutes, span, amount) in [
        (1, ReplySpan.hour, 1),
        (60, ReplySpan.hour, 1),
        (61, ReplySpan.hours, 2),
        (23 * 60, ReplySpan.hours, 23),
        (23 * 60 + 1, ReplySpan.days, 1),
        (25 * 60, ReplySpan.days, 2),
      ]) {
        final time = ReplyTime(minutes: minutes, count: 5);
        expect((time.span, time.amount), (span, amount), reason: '$minutes');
      }
    });
  });

  group('tenancy terms', () {
    test('a draft is offered for an accepted move-in only', () {
      expect(TenancyTerms.offeredFor(_booking()), isTrue);
      expect(TenancyTerms.offeredFor(_booking(kind: BookingKind.visit)), isFalse);
      for (final status in [BookingStatus.pending, BookingStatus.rejected, BookingStatus.cancelled]) {
        expect(TenancyTerms.offeredFor(_booking(status: status)), isFalse);
      }
    });

    test('take the rent and term from the booking, and the rest from the listing', () {
      final terms = TenancyTerms.from(_booking(months: 4), listing: _listing('p', rent: 9999), landlordName: 'Omar');
      expect((terms.studentName, terms.landlordName, terms.listingTitle), ('Sara', 'Omar', 'Nile View'));
      expect((terms.monthlyRent, terms.deposit, terms.months), (3500, 2000, 4));
      expect((terms.startDate, terms.endDate), ('2027-01-31', '2027-05-31'));
      expect(terms.rules, ['No smoking']);
    });

    test('leave blank what a removed listing would have said', () {
      final terms = TenancyTerms.from(_booking());
      expect((terms.landlordName, terms.address, terms.deposit, terms.type), ('', '', null, null));
      expect(terms.months, Booking.defaultStayMonths);
      expect(TenancyTerms.from(_booking(), listing: _listing('p')).landlordName, 'On the listing');
    });
  });

  test('the badge is read from a listing and never written', () {
    final listing = Property.fromMap('p', {'landlordVerified': true});
    expect(listing.landlordVerified, isTrue);
    expect(listing.copyWith(rating: 4).landlordVerified, isTrue);
    expect(listing.toMap().containsKey('landlordVerified'), isFalse);
    expect(Property.serverManagedKeys, contains('landlordVerified'));
    expect(Property.fromMap('p', {}).landlordVerified, isFalse);
  });

  test('a request report keeps its fields, and reports the other party', () {
    const report = BookingReport(
      id: 'b1__l',
      bookingId: 'b1',
      propertyId: 'p',
      propertyTitle: 'Nile View',
      studentId: 's',
      landlordId: 'l',
      reporterId: 'l',
      text: 'Notes',
      reason: 'Did not show up',
      status: 'open',
      createdAt: 7,
    );
    final read = BookingReport.fromMap(report.id, report.toMap());
    expect(read.toMap(), report.toMap());
    expect(BookingReport.idFor('b1', 'l'), report.id);
    expect(report.reportedId, 's');
    expect(BookingReport.fromMap('x', {...report.toMap(), 'reporterId': 's'}).reportedId, 'l');
  });
}
