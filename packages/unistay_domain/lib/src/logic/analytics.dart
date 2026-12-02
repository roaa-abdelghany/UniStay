/// The landlord's analytics, worked out from listings, their requests and their reviews.
///
/// Every list given here must be complete: nothing in a result says that it covers only a part.
library;

import 'dart:math' as math;

import '../enums.dart';
import '../models/booking.dart';
import '../models/property.dart';
import '../models/review.dart';

/// Where a request stands: its stored status, with a request nobody answered before its date
/// counted apart (see [Booking.isExpired]).
enum RequestState {
  pending,
  expired,
  accepted,
  rejected,
  cancelled;

  /// [todayIso] is `yyyy-MM-dd`.
  static RequestState of(Booking b, String todayIso) => switch (b.status) {
        BookingStatus.pending => b.isExpired(todayIso) ? expired : pending,
        BookingStatus.accepted => accepted,
        BookingStatus.rejected => rejected,
        BookingStatus.cancelled => cancelled,
      };
}

/// Requests counted by kind and state.
class RequestTally {
  const RequestTally._(this._counts);

  factory RequestTally.of(Iterable<Booking> requests, {required String todayIso}) {
    final counts = <(BookingKind, RequestState), int>{};
    for (final b in requests) {
      final key = (b.kind, RequestState.of(b, todayIso));
      counts[key] = (counts[key] ?? 0) + 1;
    }
    return RequestTally._(counts);
  }

  final Map<(BookingKind, RequestState), int> _counts;

  /// The requests of [kind] in [state]; leaving one out counts all of them.
  int count({BookingKind? kind, RequestState? state}) => _counts.entries
      .where((e) => (kind == null || e.key.$1 == kind) && (state == null || e.key.$2 == state))
      .fold(0, (sum, e) => sum + e.value);

  int get total => count();

  /// The share (0 to 1) of all requests that are accepted now. Null when there are no requests.
  double? get acceptanceRate => shareOf(count(state: RequestState.accepted), total);

  /// The share (0 to 1) of all requests that are cancelled now, by either side. Null when there
  /// are no requests.
  double? get cancellationRate => shareOf(count(state: RequestState.cancelled), total);
}

/// [part] of [whole] as a number from 0 to 1, or null when there is nothing to take a share of.
double? shareOf(int part, int whole) => whole <= 0 ? null : part / whole;

/// [share] (0 to 1) in whole percent. Only nothing reads as 0 and only everything as 100.
int wholePercent(double share) {
  if (share <= 0) return 0;
  if (share >= 1) return 100;
  return (share * 100).round().clamp(1, 99);
}

/// The average of each category over [reviews], or null when there are none.
ReviewCategories? averageCategories(Iterable<Review> reviews) {
  var n = 0;
  var security = 0.0, cleanliness = 0.0, electricity = 0.0, water = 0.0, landlord = 0.0, value = 0.0;
  for (final r in reviews) {
    final c = r.categories;
    n++;
    security += c.security;
    cleanliness += c.cleanliness;
    electricity += c.electricity;
    water += c.water;
    landlord += c.landlord;
    value += c.value;
  }
  if (n == 0) return null;
  return ReviewCategories(
    security: security / n,
    cleanliness: cleanliness / n,
    electricity: electricity / n,
    water: water / n,
    landlord: landlord / n,
    value: value / n,
  );
}

/// The figures of one listing, or of several together.
class ListingFigures {
  const ListingFigures({
    required this.views,
    required this.saves,
    required this.reviewCount,
    this.rating,
    this.requests,
    this.categories,
  });

  /// Adds up [listings]. Requests and reviews of other listings are left out. [requests] or
  /// [reviews] is null when they could not be read, and the figures that need them are then null.
  factory ListingFigures.of(
    Iterable<Property> listings, {
    required Iterable<Booking>? requests,
    required Iterable<Review>? reviews,
    required String todayIso,
  }) {
    final ids = <String>{};
    var views = 0;
    var saves = 0;
    var reviewCount = 0;
    var stars = 0.0;
    for (final p in listings) {
      ids.add(p.id);
      views += p.views;
      saves += p.favoritesCount;
      if (p.reviewCount > 0) {
        reviewCount += p.reviewCount;
        stars += p.rating * p.reviewCount;
      }
    }
    return ListingFigures(
      views: views,
      saves: saves,
      reviewCount: reviewCount,
      rating: reviewCount == 0 ? null : stars / reviewCount,
      requests: requests == null
          ? null
          : RequestTally.of(requests.where((b) => ids.contains(b.propertyId)), todayIso: todayIso),
      categories: reviews == null ? null : averageCategories(reviews.where((r) => ids.contains(r.propertyId))),
    );
  }

  /// Lifetime total: each account counts once per listing.
  final int views;

  /// How many have the listing saved now, counted since it was published.
  final int saves;
  final int reviewCount;

  /// Average stars over every review; null without reviews.
  final double? rating;

  /// Null when the requests are not known.
  final RequestTally? requests;

  /// Null without reviews, or when they are not known.
  final ReviewCategories? categories;

  /// Views, saves, requests and accepted requests, in that order. The last two are null when the
  /// requests are not known.
  List<int?> get funnel => [views, saves, requests?.total, requests?.count(state: RequestState.accepted)];
}

/// The length (0 to 1) of each bar of a funnel: its value against the largest one, since a later
/// stage can exceed an earlier one. A value that is unknown, or a funnel of zeros, gives 0.
List<double> funnelFractions(List<int?> stages) {
  final largest = stages.fold<int>(0, (m, v) => math.max(m, v ?? 0));
  return [for (final v in stages) largest <= 0 ? 0.0 : math.max(0, v ?? 0) / largest];
}

/// One listing with its figures.
typedef ListingAnalytics = ({Property listing, ListingFigures figures});

/// The figures of each of [listings] on its own, in the same order (see [ListingFigures.of]).
List<ListingAnalytics> analyticsByListing(
  Iterable<Property> listings, {
  required Iterable<Booking>? requests,
  required Iterable<Review>? reviews,
  required String todayIso,
}) {
  Map<String, List<T>> group<T>(Iterable<T> items, String Function(T) listingId) {
    final out = <String, List<T>>{};
    for (final item in items) {
      (out[listingId(item)] ??= []).add(item);
    }
    return out;
  }

  final requestsOf = requests == null ? null : group<Booking>(requests, (b) => b.propertyId);
  final reviewsOf = reviews == null ? null : group<Review>(reviews, (r) => r.propertyId);
  return [
    for (final listing in listings)
      (
        listing: listing,
        figures: ListingFigures.of(
          [listing],
          requests: requestsOf == null ? null : requestsOf[listing.id] ?? const [],
          reviews: reviewsOf == null ? null : reviewsOf[listing.id] ?? const [],
          todayIso: todayIso,
        ),
      ),
  ];
}

/// What a list of listings can be ordered by.
enum AnalyticsMetric {
  views,
  saves,
  requests,
  bookingRequests,
  visitRequests,
  pending,
  expired,
  accepted,
  rejected,
  cancelled,
  acceptanceRate,
  cancellationRate,
  rating,
  security,
  cleanliness,
  electricity,
  water,
  landlord,
  value;

  /// The figure of [f] this stands for, or null when it has none.
  num? of(ListingFigures f) => switch (this) {
        AnalyticsMetric.views => f.views,
        AnalyticsMetric.saves => f.saves,
        AnalyticsMetric.requests => f.requests?.total,
        AnalyticsMetric.bookingRequests => f.requests?.count(kind: BookingKind.booking),
        AnalyticsMetric.visitRequests => f.requests?.count(kind: BookingKind.visit),
        AnalyticsMetric.pending => f.requests?.count(state: RequestState.pending),
        AnalyticsMetric.expired => f.requests?.count(state: RequestState.expired),
        AnalyticsMetric.accepted => f.requests?.count(state: RequestState.accepted),
        AnalyticsMetric.rejected => f.requests?.count(state: RequestState.rejected),
        AnalyticsMetric.cancelled => f.requests?.count(state: RequestState.cancelled),
        AnalyticsMetric.acceptanceRate => f.requests?.acceptanceRate,
        AnalyticsMetric.cancellationRate => f.requests?.cancellationRate,
        AnalyticsMetric.rating => f.rating,
        AnalyticsMetric.security => f.categories?.security,
        AnalyticsMetric.cleanliness => f.categories?.cleanliness,
        AnalyticsMetric.electricity => f.categories?.electricity,
        AnalyticsMetric.water => f.categories?.water,
        AnalyticsMetric.landlord => f.categories?.landlord,
        AnalyticsMetric.value => f.categories?.value,
      };
}

/// [items] with the highest [metric] first and those without one last. Ties go to the more viewed
/// listing, then by title and id, so the order never depends on the order the listings came in.
List<ListingAnalytics> sortByMetric(Iterable<ListingAnalytics> items, AnalyticsMetric metric) =>
    [...items]..sort((a, b) {
        final x = metric.of(a.figures);
        final y = metric.of(b.figures);
        if (x != y) {
          if (x == null) return 1;
          if (y == null) return -1;
          final byMetric = y.compareTo(x);
          if (byMetric != 0) return byMetric;
        }
        final byViews = b.figures.views.compareTo(a.figures.views);
        if (byViews != 0) return byViews;
        final byTitle = a.listing.title.compareTo(b.listing.title);
        return byTitle != 0 ? byTitle : a.listing.id.compareTo(b.listing.id);
      });
