import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

const _today = '2026-11-30';

Property _listing(String id,
        {int views = 0, int saves = 0, double rating = 0, int reviews = 0, String? title}) =>
    Property(
      id: id,
      title: title ?? 'Listing $id',
      address: '',
      area: '',
      university: '',
      distanceKm: 1,
      monthlyRent: 3000,
      deposit: 0,
      additionalCosts: '',
      type: PropertyType.privateRoom,
      gender: GenderPref.any,
      furnished: true,
      rooms: 1,
      availableBeds: 1,
      availability: AvailabilityStatus.available,
      featured: false,
      rating: rating,
      reviewCount: reviews,
      views: views,
      favoritesCount: saves,
      description: '',
      rules: const [],
      amenities: const [],
      photos: const [],
      landlordId: 'll',
      landlordName: '',
      landlordPhone: '',
      nearbyServices: const [],
      createdAt: 0,
    );

var _next = 0;

Booking _request(
  String listing, {
  BookingKind kind = BookingKind.booking,
  BookingStatus status = BookingStatus.pending,
  String date = '2026-12-10',
}) =>
    Booking(
      id: 'b${_next++}',
      propertyId: listing,
      propertyTitle: '',
      propertyPhoto: '',
      propertyRent: 0,
      studentId: 's',
      studentName: '',
      studentPhone: '',
      landlordId: 'll',
      kind: kind,
      date: date,
      timeSlot: '',
      roomOption: '',
      notes: '',
      status: status,
      createdAt: 0,
    );

Review _review(String listing, double score, {double? water}) => Review(
      id: 'r${_next++}',
      propertyId: listing,
      userId: 'u',
      userName: '',
      rating: score.round(),
      categories: ReviewCategories(
        security: score,
        cleanliness: score,
        electricity: score,
        water: water ?? score,
        landlord: score,
        value: score,
      ),
      comment: '',
      createdAt: 0,
    );

ListingFigures _figures(List<Property> listings, {List<Booking>? requests, List<Review>? reviews}) =>
    ListingFigures.of(listings, requests: requests, reviews: reviews, todayIso: _today);

void main() {
  group('with nothing to count', () {
    test('no listings give zeros, and no rating, rate or category', () {
      final f = _figures(const [], requests: const [], reviews: const []);

      expect([f.views, f.saves, f.reviewCount], [0, 0, 0]);
      expect(f.rating, isNull);
      expect(f.categories, isNull);
      expect(f.requests!.total, 0);
      expect(f.requests!.acceptanceRate, isNull);
      expect(f.requests!.cancellationRate, isNull);
      expect(f.funnel, [0, 0, 0, 0]);
      expect(funnelFractions(f.funnel), [0, 0, 0, 0]);
    });

    test('a listing without requests or reviews has a value for counts only', () {
      final f = _figures([_listing('a')], requests: const [], reviews: const []);

      for (final metric in AnalyticsMetric.values) {
        final isCount = metric.index <= AnalyticsMetric.cancelled.index;
        expect(metric.of(f), isCount ? 0 : isNull, reason: metric.name);
      }
    });

    test('requests and reviews that could not be read are unknown, not zero', () {
      final f = _figures([_listing('a', views: 9, saves: 2, rating: 4, reviews: 1)]);

      expect(f.requests, isNull);
      expect(f.categories, isNull);
      // These are kept on the listing itself.
      expect([f.views, f.saves, f.rating], [9, 2, 4]);
      expect(f.funnel, [9, 2, null, null]);
      expect(funnelFractions(f.funnel), [1, 2 / 9, 0, 0]);
      expect(AnalyticsMetric.requests.of(f), isNull);
      expect(AnalyticsMetric.accepted.of(f), isNull);
      expect(AnalyticsMetric.security.of(f), isNull);
    });
  });

  group('requests', () {
    test('a pending request is expired from the day after its date', () {
      RequestState state(String date, [BookingStatus status = BookingStatus.pending]) =>
          RequestState.of(_request('a', date: date, status: status), _today);

      expect(state('2026-11-29'), RequestState.expired);
      expect(state(_today), RequestState.pending);
      expect(state('2026-12-01'), RequestState.pending);
      expect(state('2020-01-01', BookingStatus.accepted), RequestState.accepted);
      expect(state('2020-01-01', BookingStatus.rejected), RequestState.rejected);
      expect(state('2020-01-01', BookingStatus.cancelled), RequestState.cancelled);
    });

    test('are counted by kind and state', () {
      final tally = RequestTally.of([
        _request('a'),
        _request('a', date: '2026-01-01'),
        _request('a', status: BookingStatus.accepted),
        _request('a', status: BookingStatus.accepted, kind: BookingKind.visit),
        _request('a', status: BookingStatus.rejected, kind: BookingKind.visit),
        _request('a', status: BookingStatus.cancelled),
        _request('a', kind: BookingKind.visit),
        _request('a', kind: BookingKind.visit),
      ], todayIso: _today);

      expect(tally.total, 8);
      expect(tally.count(kind: BookingKind.booking), 4);
      expect(tally.count(kind: BookingKind.visit), 4);
      expect(tally.count(state: RequestState.pending), 3);
      expect(tally.count(state: RequestState.expired), 1);
      expect(tally.count(state: RequestState.accepted), 2);
      expect(tally.count(kind: BookingKind.visit, state: RequestState.pending), 2);
      expect(tally.count(kind: BookingKind.booking, state: RequestState.rejected), 0);
      // Of all requests, whatever their state.
      expect(tally.acceptanceRate, 2 / 8);
      expect(tally.cancellationRate, 1 / 8);
    });

    test('rates of zero are zero, not unknown', () {
      final tally = RequestTally.of([_request('a')], todayIso: _today);

      expect(tally.acceptanceRate, 0);
      expect(tally.cancellationRate, 0);
    });

    test('every one of a long list is counted', () {
      final tally = RequestTally.of(
        [for (var i = 0; i < 1234; i++) _request('a', status: BookingStatus.accepted)],
        todayIso: _today,
      );

      expect(tally.total, 1234);
      expect(tally.acceptanceRate, 1);
    });
  });

  test('a share of nothing is unknown', () {
    expect(shareOf(0, 0), isNull);
    expect(shareOf(3, 0), isNull);
    expect(shareOf(0, 4), 0);
    expect(shareOf(1, 4), 0.25);
  });

  test('only nothing reads as 0 percent and only everything as 100', () {
    expect(wholePercent(0), 0);
    expect(wholePercent(0.001), 1);
    expect(wholePercent(0.25), 25);
    expect(wholePercent(2 / 3), 67);
    expect(wholePercent(0.999), 99);
    expect(wholePercent(1), 100);
  });

  test('funnel bars are measured against the largest stage, which need not be the first', () {
    expect(funnelFractions([10, 5, 2, 1]), [1, 0.5, 0.2, 0.1]);
    expect(funnelFractions([2, 0, 8, 4]), [0.25, 0, 1, 0.5]);
    expect(funnelFractions(const []), isEmpty);
  });

  test('category scores are averaged over the reviews', () {
    final c = averageCategories([_review('a', 5, water: 1), _review('a', 2, water: 2)])!;

    expect(c.security, 3.5);
    expect(c.water, 1.5);
    expect(c.value, 3.5);
    expect(averageCategories(const []), isNull);
  });

  group('several listings', () {
    final listings = [
      _listing('a', views: 100, saves: 10, rating: 5, reviews: 1),
      _listing('b', views: 20, saves: 4, rating: 2, reviews: 3),
      _listing('c', views: 3),
    ];
    final requests = [
      _request('a', status: BookingStatus.accepted),
      _request('b'),
      _request('b', kind: BookingKind.visit, status: BookingStatus.cancelled),
      // A listing that is no longer there.
      _request('gone', status: BookingStatus.accepted),
    ];
    final reviews = [_review('a', 5), _review('b', 2), _review('b', 2), _review('b', 2), _review('gone', 1)];

    test('add up, weighting the rating by the number of reviews', () {
      final f = _figures(listings, requests: requests, reviews: reviews);

      expect([f.views, f.saves, f.reviewCount], [123, 14, 4]);
      expect(f.rating, 2.75);
      expect(f.categories!.security, 2.75);
      expect(f.requests!.total, 3);
      expect(f.funnel, [123, 14, 3, 1]);
    });

    test('are each worked out from their own requests and reviews', () {
      final each = analyticsByListing(listings, requests: requests, reviews: reviews, todayIso: _today);

      expect([for (final e in each) e.listing.id], ['a', 'b', 'c']);
      expect([for (final e in each) e.figures.requests!.total], [1, 2, 0]);
      expect(each[1].figures.requests!.cancellationRate, 0.5);
      expect(each[1].figures.categories!.landlord, 2);
      expect(each[2].figures.categories, isNull);
      expect(each[2].figures.rating, isNull);
    });

    test('stay unknown one by one when a list could not be read', () {
      final each = analyticsByListing(listings, requests: null, reviews: reviews, todayIso: _today);

      expect(each.map((e) => e.figures.requests), everyElement(isNull));
      expect(each.first.figures.categories, isNotNull);
    });

    test('sort by any figure, highest first, with those that have none last', () {
      final each = analyticsByListing(listings, requests: requests, reviews: reviews, todayIso: _today);
      List<String> order(AnalyticsMetric m) => [for (final e in sortByMetric(each, m)) e.listing.id];

      expect(order(AnalyticsMetric.views), ['a', 'b', 'c']);
      expect(order(AnalyticsMetric.requests), ['b', 'a', 'c']);
      expect(order(AnalyticsMetric.visitRequests), ['b', 'a', 'c']);
      expect(order(AnalyticsMetric.accepted), ['a', 'b', 'c']);
      expect(order(AnalyticsMetric.cancellationRate), ['b', 'a', 'c']);
      expect(order(AnalyticsMetric.rating), ['a', 'b', 'c']);
      expect(order(AnalyticsMetric.water), ['a', 'b', 'c']);
      for (final m in AnalyticsMetric.values) {
        expect(order(m).toSet(), {'a', 'b', 'c'}, reason: m.name);
      }
      // The list given is left as it was.
      expect([for (final e in each) e.listing.id], ['a', 'b', 'c']);
    });

    test('ties go to the more viewed listing, then by title', () {
      final tied = analyticsByListing(
        [_listing('1', title: 'B'), _listing('2', title: 'A'), _listing('3', title: 'C', views: 1)],
        requests: const [],
        reviews: const [],
        todayIso: _today,
      );

      for (final input in [tied, tied.reversed.toList()]) {
        for (final m in [AnalyticsMetric.saves, AnalyticsMetric.rating]) {
          expect([for (final e in sortByMetric(input, m)) e.listing.id], ['3', '2', '1'], reason: m.name);
        }
      }
    });
  });
}
