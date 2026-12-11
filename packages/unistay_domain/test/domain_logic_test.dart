import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

Property _p(String id,
        {int rent = 3000,
        double km = 1,
        bool featured = false,
        String uni = '6th of October University',
        AvailabilityStatus availability = AvailabilityStatus.available,
        GenderPref gender = GenderPref.any,
        PropertyType type = PropertyType.apartment,
        double rating = 4.5}) =>
    Property(
      id: id,
      title: 'Prop $id',
      address: 'Street $id',
      area: 'Area $id',
      university: uni,
      distanceKm: km,
      monthlyRent: rent,
      deposit: rent,
      additionalCosts: '',
      type: type,
      gender: gender,
      furnished: true,
      rooms: 2,
      availableBeds: 1,
      availability: availability,
      featured: featured,
      rating: rating,
      reviewCount: 1,
      views: 0,
      favoritesCount: 0,
      description: '',
      rules: const [],
      amenities: const ['Wi-Fi'],
      photos: const [],
      landlordId: 'l',
      landlordName: 'L',
      landlordPhone: '',
      nearbyServices: const [],
      createdAt: 0,
    );

Booking _b({
  String propertyId = 'p',
  BookingKind kind = BookingKind.visit,
  String date = '2026-12-01',
  BookingStatus status = BookingStatus.pending,
  String studentId = 's',
  int? durationMonths,
}) =>
    Booking(
      id: 'b',
      propertyId: propertyId,
      propertyTitle: 'T',
      propertyPhoto: '',
      propertyRent: 0,
      studentId: studentId,
      studentName: 'S',
      studentPhone: '',
      landlordId: 'l',
      kind: kind,
      date: date,
      timeSlot: '10:00',
      durationMonths: durationMonths,
      roomOption: '',
      notes: '',
      status: status,
      createdAt: 0,
    );

const _today = '2026-11-28';

void main() {
  test('filters by rent and sorts by price (no cap at the slider maximum)', () {
    final res = queryProperties(
      [_p('a', rent: 5000), _p('b', rent: 2000), _p('c', rent: 12000)],
      filters: FilterState.defaults.copyWith(sortBy: SortBy.priceAsc),
    );
    expect(res.map((p) => p.id), ['b', 'a', 'c']);
  });

  test('a rent cap below the slider maximum excludes pricier listings', () {
    final res = queryProperties(
      [_p('a', rent: 5000), _p('b', rent: 2000), _p('c', rent: 12000)],
      filters: FilterState.defaults.copyWith(maxRent: 8000, sortBy: SortBy.priceAsc),
    );
    expect(res.map((p) => p.id), ['b', 'a']);
  });

  test('the distance cap applies only below the slider maximum', () {
    final props = [_p('near', km: 0.5), _p('far', km: 12)];
    expect(queryProperties(props).map((p) => p.id), ['near', 'far']);
    expect(
      queryProperties(props, filters: FilterState.defaults.copyWith(maxDistance: 5))
          .map((p) => p.id),
      ['near'],
    );
  });

  test('default filters start rent at 0 and use the slider constants', () {
    expect(FilterState.defaults.minRent, 0);
    expect(FilterState.defaults.maxRent, FilterState.rentSliderMax);
    expect(FilterState.defaults.maxDistance, FilterState.distanceSliderMax);
  });

  test('recommended sort puts featured first', () {
    final res = queryProperties([_p('a'), _p('b', featured: true)]);
    expect(res.first.id, 'b');
  });

  test('recommendations skip fully booked and score a good fit high', () {
    const user = UserProfile(id: 'u', name: 'S D', email: 's@x.com', role: UserRole.student, budget: 4000);
    final recs = computeRecommendations(user, [
      _p('a', rent: 3000, km: 0.5),
      _p('b', availability: AvailabilityStatus.fullyBooked),
    ]);
    expect(recs.single.propertyId, 'a');
    expect(recs.single.matchScore, inInclusiveRange(70, 100));
  });

  test('recommendations exclude listings restricted to the other gender', () {
    const user = UserProfile(
      id: 'u',
      name: 'S D',
      email: 's@x.com',
      role: UserRole.student,
      preferredGender: GenderPref.female,
    );
    final recs = computeRecommendations(user, [
      _p('male', gender: GenderPref.male),
      _p('female', gender: GenderPref.female),
      _p('any'),
    ], limit: 5);
    expect(recs.map((r) => r.propertyId), containsAll(['female', 'any']));
    expect(recs.map((r) => r.propertyId), isNot(contains('male')));
  });

  test('the preferred property type ranks higher without hiding other types', () {
    const user = UserProfile(
      id: 'u',
      name: 'S D',
      email: 's@x.com',
      role: UserRole.student,
      preferredType: PropertyType.bed,
    );
    final listings = [
      _p('apartment', rating: 4.9),
      _p('bed', type: PropertyType.bed, rating: 4.0),
    ];
    expect(computeRecommendations(user, listings).map((r) => r.propertyId), ['bed', 'apartment']);

    // "Any" leaves the order to the other rules, here the rating.
    final any = computeRecommendations(user.copyWith(clearPreferredType: true), listings);
    expect(any.map((r) => r.propertyId), ['apartment', 'bed']);
  });

  test('between otherwise equal listings the higher rating ranks first', () {
    final recs = computeRecommendations(null, [
      _p('low', rating: 4.0),
      _p('high', rating: 4.9),
    ]);
    expect(recs.map((r) => r.propertyId), ['high', 'low']);
    expect(recs.first.matchScore, greaterThanOrEqualTo(recs.last.matchScore));
  });

  test('recommendation fallback reason uses the rating only when it is set', () {
    final rated = computeRecommendations(null, [_p('a', rent: 9000, km: 5, uni: 'Elsewhere')]);
    expect(rated.single.reason, 'Top rated (4.5★) student housing');

    final unrated = computeRecommendations(
        null, [_p('a', rent: 9000, km: 5, uni: 'Elsewhere', rating: 0)]);
    expect(unrated.single.reason, 'Available student housing');
  });

  test('blank recent searches do not match every listing', () {
    const user = UserProfile(
      id: 'u',
      name: 'S D',
      email: 's@x.com',
      role: UserRole.student,
      recentSearches: ['   '],
    );
    final rec = computeRecommendations(user, [_p('a', rent: 9000, km: 5, uni: 'Elsewhere')]);
    expect(rec.single.reason, isNot(contains('recent search')));
  });

  test('thread ids are symmetric', () {
    expect(ChatMessage.threadIdFor('p', 'x', 'y'), ChatMessage.threadIdFor('p', 'y', 'x'));
  });

  test('a conversation record reads from the point of view of either person', () {
    final c = Conversation.fromMap('p__l__s', {
      'participants': ['l', 's'],
      'names': {'l': 'Lina', 's': ''},
      'propertyId': 'p',
      'propertyTitle': 'Garden Rooms',
      'listingRemoved': true,
      'lastText': 'Hello',
      'lastSenderId': 's',
      'updatedAt': 1700000000000,
      'unread': {'l': 2, 's': 0},
    });
    expect([c.id, c.peerId('l'), c.peerId('s')], ['p__l__s', 's', 'l']);
    expect([c.nameOf('l'), c.nameOf('s'), c.nameOf('x')], ['Lina', '', '']);
    expect([c.unreadFor('l'), c.unreadFor('s'), c.unreadFor('x')], [2, 0, 0]);
    expect([c.listingRemoved, c.updatedAt, c.lastSenderId], [true, 1700000000000, 's']);

    final bad = Conversation.fromMap('x', {'participants': 7, 'names': [], 'unread': 'many', 'updatedAt': 'no'});
    expect([bad.peerId('l'), bad.nameOf('l'), bad.unreadFor('l'), bad.updatedAt, bad.listingRemoved],
        ['', '', 0, 0, false]);
  });

  test('malformed maps read as defaults instead of throwing', () {
    final Map<String, dynamic> bad = {
      'title': 7,
      'type': 3,
      'gender': [],
      'availability': {},
      'videoUrl': 9,
      'landlordAvatarUrl': true,
      'nearbyServices': [
        {'name': 'x', 'type': 5, 'distance': 1},
      ],
      'createdAt': 'nope',
    };
    expect(() => Property.fromMap('x', bad), returnsNormally);
    final p = Property.fromMap('x', bad);
    expect(p.videoUrl, isNull);
    expect(p.type, PropertyType.privateRoom);

    expect(
      () => UserProfile.fromMap('u', {'role': 1, 'avatarUrl': 2, 'preferredGender': 3}),
      returnsNormally,
    );
    expect(() => Booking.fromMap('b', {'kind': 1, 'status': 2}), returnsNormally);
    expect(() => AppNotification.fromMap('n', {'type': 1, 'senderId': 2}), returnsNormally);
    expect(() => Review.fromMap('r', {'userAvatarUrl': 1}), returnsNormally);
    expect(() => Report.fromMap('r', {'status': 1}), returnsNormally);
  });

  test('review ids and averages are unrounded and reversible', () {
    expect(Review.idFor('p', 'u'), 'p__u');

    final afterAdd = Review.averageAfterAdding(4.0, 2, 5);
    expect(afterAdd, closeTo(13 / 3, 1e-9));
    expect(Review.averageAfterRemoving(afterAdd, 3, 5), closeTo(4.0, 1e-9));
    expect(Review.averageAfterRemoving(4.5, 1, 4), 0.0);
    expect(Review.averageAfterRemoving(5, 2, 1), 5.0);
  });

  test('availability after a bed edit', () {
    expect(Property.availabilityAfterEdit(beds: 0), AvailabilityStatus.fullyBooked);
    expect(
      Property.availabilityAfterEdit(
          beds: 2, previousBeds: 0, current: AvailabilityStatus.fullyBooked),
      AvailabilityStatus.available,
    );
    expect(
      Property.availabilityAfterEdit(
          beds: 2, previousBeds: 2, current: AvailabilityStatus.fullyBooked),
      AvailabilityStatus.fullyBooked,
    );
    expect(
      Property.availabilityAfterEdit(beds: 3, previousBeds: 2, current: AvailabilityStatus.fewLeft),
      AvailabilityStatus.fewLeft,
    );
  });

  test('toEditableMap drops server-managed keys only', () {
    final m = _p('a').toEditableMap();
    expect(m.keys.toSet().intersection(Property.serverManagedKeys), isEmpty);
    expect(m['title'], 'Prop a');
    expect(m.containsKey('monthlyRent'), isTrue);
  });

  test('an edit that leaves the beds alone writes neither the free beds nor the availability', () {
    final all = _p('a').toEditableMap();
    final kept = _p('a').toEditableMap(keepBeds: true);
    expect(all.keys.toSet().difference(kept.keys.toSet()), {'availableBeds', 'availability'});
  });

  test('an owner may delete a listing only while it has no reviews', () {
    expect(_p('a').copyWith(reviewCount: 0).ownerMayDelete, isTrue);
    expect(_p('a').copyWith(reviewCount: 1).ownerMayDelete, isFalse);
  });

  test('a stay allows a review from its day, counted two hours ahead of UTC as the rules do', () {
    // 21:59 UTC is still the 9th; a minute later it is the 10th.
    final before = DateTime.utc(2026, 12, 9, 21, 59);
    final after = DateTime.utc(2026, 12, 9, 22);
    expect(Review.rulesDay(before), 20261209);
    expect(Review.rulesDay(after), 20261210);
    // The same instants given in the device's own time zone.
    expect(Review.rulesDay(after.toLocal()), 20261210);
    expect(Review.stayHasBegun(20261210, before), isFalse);
    expect(Review.stayHasBegun(20261210, after), isTrue);
    expect(Review.stayHasBegun(20261201, after), isTrue);
    expect(Review.stayHasBegun(20270101, after), isFalse);
  });

  test('bookings are upcoming only while active and not past', () {
    expect(_b(date: '2026-12-01').isUpcoming(_today), isTrue);
    expect(_b(date: _today, status: BookingStatus.accepted).isUpcoming(_today), isTrue);
    expect(_b(date: '2026-11-27').isUpcoming(_today), isFalse);
    expect(_b(status: BookingStatus.cancelled).isUpcoming(_today), isFalse);
    expect(_b(status: BookingStatus.rejected).isUpcoming(_today), isFalse);
  });

  test('a move-in ends its months after it starts, 12 when not said; a visit ends on its day', () {
    String end(String date, {int? months, BookingKind kind = BookingKind.booking}) =>
        _b(date: date, kind: kind, durationMonths: months).endDate;

    expect(end('2026-09-01', months: 9), '2027-06-01');
    expect(end('2026-09-01'), '2027-09-01');
    expect(end('2027-01-31', months: 1), '2027-02-28');
    expect(end('2027-11-30', months: 3), '2028-02-29');
    expect(end('soon', months: 3), 'soon');
    expect(end('2026-09-01', months: 9, kind: BookingKind.visit), '2026-09-01');
  });

  test('an accepted move-in stays upcoming until its stay ends', () {
    // From 2026-08-01 for 4 months: until 2026-12-01, that day included.
    Booking stay(BookingStatus status, {int? months = 4}) =>
        _b(date: '2026-08-01', kind: BookingKind.booking, status: status, durationMonths: months);

    expect(stay(BookingStatus.accepted).isUpcoming(_today), isTrue);
    expect(stay(BookingStatus.accepted).isUpcoming('2026-12-01'), isTrue);
    expect(stay(BookingStatus.accepted).isUpcoming('2026-12-02'), isFalse);
    expect(stay(BookingStatus.accepted, months: null).isUpcoming('2027-08-01'), isTrue);
    expect(stay(BookingStatus.accepted, months: null).isUpcoming('2027-08-02'), isFalse);
    // Only an accepted one: a request nobody answered ends with its date.
    expect(stay(BookingStatus.pending).isUpcoming(_today), isFalse);
    expect(stay(BookingStatus.cancelled).isUpcoming(_today), isFalse);
    // A visit is over after its day, accepted or not.
    expect(_b(date: '2026-08-01', status: BookingStatus.accepted).isUpcoming(_today), isFalse);
    // The stay under way blocks another request for the listing.
    expect(hasActiveRequest([stay(BookingStatus.accepted)], 'p', BookingKind.booking, _today), isTrue);
  });

  test('only a pending request whose date has passed is expired', () {
    expect(_b(date: '2026-11-27').isExpired(_today), isTrue);
    expect(_b(date: _today).isExpired(_today), isFalse);
    expect(_b(date: '2026-12-01').isExpired(_today), isFalse);
    for (final status in [BookingStatus.accepted, BookingStatus.rejected, BookingStatus.cancelled]) {
      expect(_b(date: '2026-11-27', status: status).isExpired(_today), isFalse);
    }
    // Display only: the stored status stays pending.
    expect(_b(date: '2026-11-27').toMap()['status'], 'Pending');
  });

  test('hasActiveRequest matches property, kind and an upcoming active status', () {
    final bookings = [_b()];
    expect(hasActiveRequest(bookings, 'p', BookingKind.visit, _today), isTrue);
    expect(hasActiveRequest(bookings, 'p', BookingKind.booking, _today), isFalse);
    expect(hasActiveRequest(bookings, 'other', BookingKind.visit, _today), isFalse);
    expect(
      hasActiveRequest([_b(status: BookingStatus.rejected)], 'p', BookingKind.visit, _today),
      isFalse,
    );
    expect(hasActiveRequest(const [], 'p', BookingKind.visit, _today), isFalse);
  });

  test('reports are keyed by listing and reporter', () {
    expect(Report.idFor('p', 'u'), 'p__u');
    final r = Report.fromMap('p__u', {'status': 'resolved'});
    expect(r.isOpen, isFalse);
    expect(Report.fromMap('p__u', {}).isOpen, isTrue);
  });

  test('initialsOf uses code points and tolerates blank names', () {
    expect(initialsOf('Sara Adel'), 'SA');
    expect(initialsOf('  '), '');
    expect(initialsOf('😀 Ali'), '😀A');
  });

  test('copyWith sets or clears the preferred property type', () {
    const base = UserProfile(
      id: 'u',
      name: 'S',
      email: 's@x.com',
      role: UserRole.student,
      preferredType: PropertyType.bed,
    );
    expect(base.copyWith(name: 'T').preferredType, PropertyType.bed);
    expect(base.copyWith(preferredType: PropertyType.apartment).preferredType,
        PropertyType.apartment);
    expect(base.copyWith(clearPreferredType: true).preferredType, isNull);
  });
}
