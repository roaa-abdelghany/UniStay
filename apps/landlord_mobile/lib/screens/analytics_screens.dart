import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import '../state/landlord_state.dart';
import '../widgets/hidden_listing_mark.dart';

/// The landlord's figures: of every listing together, with the listings under them, or of the one
/// in [propertyId].
class AnalyticsScreen extends StatelessWidget {
  const AnalyticsScreen({super.key, this.propertyId});

  final String? propertyId;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final uid = context.watch<SessionCubit>().state.profile?.id;
    if (uid == null) {
      return Scaffold(backgroundColor: p.background, body: const Center(child: CircularProgressIndicator()));
    }
    return _Analytics(key: ValueKey((uid, propertyId)), landlordId: uid, propertyId: propertyId);
  }
}

/// What was read for the page. Each list is complete; null when it could not be read.
class _Data {
  const _Data(
      {required this.listings,
      required this.today,
      this.requests,
      this.reviews,
      this.daily,
      this.replyTime,
      this.replyTimeRead = false});

  /// The listings the page is about.
  final List<Property> listings;

  /// The date in Cairo when the page was read: the last day of the daily figures.
  final DateTime today;
  final List<Booking>? requests;
  final List<Review>? reviews;

  /// The daily figures of the listings, as far back as the longest of [dailyRanges].
  final List<DailyStats>? daily;

  /// The landlord's typical reply time, null while there is too little to say. Only meaningful when
  /// [replyTimeRead].
  final ReplyTime? replyTime;
  final bool replyTimeRead;
}

class _Analytics extends StatefulWidget {
  const _Analytics({super.key, required this.landlordId, this.propertyId});

  final String landlordId;
  final String? propertyId;

  @override
  State<_Analytics> createState() => _AnalyticsState();
}

class _AnalyticsState extends State<_Analytics> {
  late Future<_Data> _data = _load();
  AnalyticsMetric _sort = AnalyticsMetric.views;
  int _days = 30;
  DailyMetric _daily = DailyMetric.views;

  Future<_Data> _load() async {
    final services = context.services;
    final me = widget.landlordId;
    final id = widget.propertyId;
    final today = cairoDate(DateTime.now());
    // Read here rather than taken from the live list, which stops at a page.
    final all = await services.properties.allByLandlord(me);
    final listings = id == null ? all : [for (final x in all) if (x.id == id) x];
    if (listings.isEmpty) return _Data(listings: listings, today: today);
    // The listings carry some figures themselves, so the page shows those when a list fails.
    Future<T?> orNull<T>(Future<T> Function() read) async {
      try {
        return await read();
      } catch (_) {
        return null;
      }
    }

    final requests = orNull(() => services.bookings.allForLandlord(me, propertyId: id));
    final reviews = orNull(() => services.reviews.allForProperties([for (final x in listings) x.id]));
    final fromDay = dayId(lastDays(today, dailyRanges.last).first);
    final daily = orNull(() => Future.wait([
          for (final x in listings) services.properties.dailyStats(x.id, landlordId: me, fromDay: fromDay),
        ]));
    // The landlord's own figure, so it is shown with all the listings only.
    final reply = id != null ? null : orNull(() async => (time: await services.users.replyTime(me)));
    final replyRead = await reply;
    return _Data(
      listings: listings,
      today: today,
      replyTime: replyRead?.time,
      replyTimeRead: replyRead != null,
      requests: await requests,
      reviews: await reviews,
      daily: (await daily)?.expand((days) => days).toList(),
    );
  }

  void _reload() => setState(() {
        _data = _load();
      });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Scaffold(
      backgroundColor: p.background,
      appBar: SubHeader(
        title: l.analyticsTitle,
        // A link straight to this page has nothing to go back to.
        onBack: () => Navigator.of(context).canPop()
            ? Navigator.of(context).pop()
            : context.go(LandlordRoutes.dashboard),
        trailing: CircleIconBtn(
          icon: Icons.refresh_rounded,
          tooltip: l.commonRefresh,
          onPressed: _reload,
          foreground: p.textBody,
        ),
      ),
      body: FutureBuilder<_Data>(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _page([
              EmptyState(
                icon: Icons.cloud_off_rounded,
                title: l.analyticsLoadFailed,
                actionLabel: l.commonRetry,
                onAction: _reload,
              ),
            ]);
          }
          final data = snapshot.data!;
          if (data.listings.isEmpty) {
            return _page([
              widget.propertyId == null
                  ? EmptyState(
                      icon: Icons.apartment_rounded,
                      title: l.landlordNoPropertiesTitle,
                      subtitle: l.landlordNoPropertiesSubtitle,
                    )
                  : EmptyState(icon: Icons.apartment_rounded, title: l.landlordListingGone),
            ]);
          }
          return _page(_content(data));
        },
      ),
    );
  }

  Widget _page(List<Widget> children) => ListView(padding: const EdgeInsets.all(16), children: children);

  List<Widget> _content(_Data data) {
    final p = context.palette;
    final l = context.l10n;
    final today = isoDate(DateTime.now());
    final one = widget.propertyId != null;
    final figures = ListingFigures.of(data.listings,
        requests: data.requests, reviews: data.reviews, todayIso: today);

    return [
      UserText(one ? data.listings.first.title : l.analyticsAllProperties,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.textPrimary)),
      if (one) HiddenListingMark(listing: data.listings.first, padding: const EdgeInsets.only(top: 6)),
      const SizedBox(height: 6),
      Text(l.analyticsLifetimeNote, style: TextStyle(fontSize: 14, color: p.textSecondary)),
      const SizedBox(height: 12),
      _Totals(figures: figures),
      const SizedBox(height: 12),
      _Funnel(figures: figures),
      const SizedBox(height: 12),
      _Requests(tally: figures.requests, onRetry: _reload),
      const SizedBox(height: 12),
      if (!one) ...[
        _Reply(time: data.replyTime, read: data.replyTimeRead, onRetry: _reload),
        const SizedBox(height: 12),
      ],
      _Ratings(figures: figures, reviewsRead: data.reviews != null, onRetry: _reload),
      const SizedBox(height: 12),
      _Daily(
        stats: data.daily,
        today: data.today,
        days: _days,
        metric: _daily,
        onDays: (days) => setState(() => _days = days),
        onMetric: (metric) => setState(() => _daily = metric),
        onRetry: _reload,
      ),
      // The one place an owner reads what was written about a listing, and may report it.
      if (one && (data.reviews?.isNotEmpty ?? false)) ...[
        const SizedBox(height: 20),
        SectionHeader(title: l.commonReviews),
        for (final review in [...data.reviews!]..sort((a, b) => b.createdAt.compareTo(a.createdAt)))
          Padding(
            key: ValueKey('review-${review.id}'),
            padding: const EdgeInsets.only(bottom: 12),
            child: ReviewCard(review: review),
          ),
      ],
      if (!one) ...[
        const SizedBox(height: 20),
        SectionHeader(title: l.analyticsByProperty),
        UniDropdown<AnalyticsMetric>(
          key: const ValueKey('analytics-sort'),
          label: l.analyticsSortBy,
          value: _sort,
          items: AnalyticsMetric.values,
          labelOf: (m) => _metricLabel(l, m),
          onChanged: (m) => setState(() => _sort = m),
        ),
        const SizedBox(height: 12),
        for (final entry in sortByMetric(
            analyticsByListing(data.listings,
                requests: data.requests, reviews: data.reviews, todayIso: today),
            _sort))
          Padding(
            key: ValueKey(entry.listing.id),
            padding: const EdgeInsets.only(bottom: 12),
            child: _ListingCard(entry: entry, metric: _sort),
          ),
      ],
    ];
  }
}

String _metricLabel(AppLocalizations l, AnalyticsMetric m) {
  String state(BookingStatus s) => l.analyticsStatusRequests(s.localized(l));
  String category(String key) => l.analyticsCategoryScore(reviewCategoryLabel(l, key));
  return switch (m) {
    AnalyticsMetric.views => l.analyticsViews,
    AnalyticsMetric.saves => l.analyticsSaves,
    AnalyticsMetric.requests => l.analyticsRequests,
    AnalyticsMetric.bookingRequests => l.requestKindBookings,
    AnalyticsMetric.visitRequests => l.requestKindVisits,
    AnalyticsMetric.pending => state(BookingStatus.pending),
    AnalyticsMetric.expired => l.analyticsStatusRequests(l.bookingStatusExpired),
    AnalyticsMetric.accepted => state(BookingStatus.accepted),
    AnalyticsMetric.rejected => state(BookingStatus.rejected),
    AnalyticsMetric.cancelled => state(BookingStatus.cancelled),
    AnalyticsMetric.acceptanceRate => l.analyticsAcceptanceRate,
    AnalyticsMetric.cancellationRate => l.analyticsCancellationRate,
    AnalyticsMetric.rating => l.analyticsRating,
    AnalyticsMetric.security => category('Security'),
    AnalyticsMetric.cleanliness => category('Cleanliness'),
    AnalyticsMetric.electricity => category('Electricity'),
    AnalyticsMetric.water => category('Water'),
    AnalyticsMetric.landlord => category('Landlord'),
    AnalyticsMetric.value => category('Value'),
  };
}

String _stateLabel(AppLocalizations l, RequestState s) => switch (s) {
      RequestState.pending => l.bookingStatusPending,
      RequestState.expired => l.bookingStatusExpired,
      RequestState.accepted => l.bookingStatusAccepted,
      RequestState.rejected => l.bookingStatusRejected,
      RequestState.cancelled => l.bookingStatusCancelled,
    };

/// A figure that is not known, or that there is nothing to work out from.
const _none = '–';

String _count(int? v) => v == null ? _none : formatNumber(v);

String _rate(AppLocalizations l, double? share) => share == null ? _none : l.analyticsPercent(wholePercent(share));

String _score(double? v) => v == null ? _none : formatRating(v);

String _metricValue(AppLocalizations l, AnalyticsMetric m, ListingFigures f) {
  final v = m.of(f);
  return switch (m) {
    AnalyticsMetric.acceptanceRate || AnalyticsMetric.cancellationRate => _rate(l, v?.toDouble()),
    AnalyticsMetric.rating ||
    AnalyticsMetric.security ||
    AnalyticsMetric.cleanliness ||
    AnalyticsMetric.electricity ||
    AnalyticsMetric.water ||
    AnalyticsMetric.landlord ||
    AnalyticsMetric.value =>
      _score(v?.toDouble()),
    _ => _count(v?.toInt()),
  };
}

/// A titled card.
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SurfaceCard(
        shadow: false,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: context.palette.textPrimary)),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      );
}

/// A number, left to right in either language.
class _Number extends StatelessWidget {
  const _Number(this.text, {super.key, this.size = 14});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => Text(text,
      textDirection: TextDirection.ltr,
      style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: context.palette.textPrimary));
}

class _Totals extends StatelessWidget {
  const _Totals({required this.figures});

  final ListingFigures figures;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final totals = [
      ('views', l.analyticsViews, figures.views),
      ('saves', l.analyticsSaves, figures.saves),
      ('requests', l.analyticsRequests, figures.requests?.total),
    ];
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < totals.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: SurfaceCard(
                shadow: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Number(_count(totals[i].$3), key: ValueKey('total-${totals[i].$1}'), size: 18),
                    Text(totals[i].$2, style: TextStyle(fontSize: 12, color: p.textSecondary)),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A label and its value, with a horizontal bar under them filled to [fraction].
class _Bar extends StatelessWidget {
  const _Bar({super.key, required this.label, required this.value, required this.fraction});

  final String label;
  final String value;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(label, style: TextStyle(fontSize: 14, color: p.textBody))),
                const SizedBox(width: 8),
                _Number(value),
              ],
            ),
            const SizedBox(height: 4),
            // Fills from the start, so from the right in Arabic. The value above says it.
            ExcludeSemantics(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: fraction.clamp(0, 1).toDouble(),
                  minHeight: 8,
                  backgroundColor: p.chip,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Funnel extends StatelessWidget {
  const _Funnel({required this.figures});

  final ListingFigures figures;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final labels = [l.analyticsViews, l.analyticsSaves, l.analyticsRequests, l.bookingStatusAccepted];
    final values = figures.funnel;
    final fractions = funnelFractions(values);
    return _Section(
      title: l.analyticsFunnelTitle,
      children: [
        for (var i = 0; i < values.length; i++)
          _Bar(key: ValueKey('funnel-$i'), label: labels[i], value: _count(values[i]), fraction: fractions[i]),
      ],
    );
  }
}

/// Says that a list could not be read, and offers to read it again.
class _Unread extends StatelessWidget {
  const _Unread({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message, style: TextStyle(fontSize: 14, color: context.palette.dangerText)),
          TextButton(onPressed: onRetry, child: Text(context.l10n.commonRetry)),
        ],
      );
}

class _Requests extends StatelessWidget {
  const _Requests({required this.tally, required this.onRetry});

  /// Null when the requests could not be read.
  final RequestTally? tally;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final t = tally;

    Widget head(String text, [TextAlign align = TextAlign.end]) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Text(text,
              textAlign: align,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.textSecondary)),
        );
    TableRow row(String label, RequestState? state) => TableRow(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Text(label, style: TextStyle(fontSize: 14, color: p.textBody)),
            ),
            for (final kind in [BookingKind.booking, BookingKind.visit, null])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                // Aligned by the page's direction; the number's own is always left to right.
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: _Number(formatNumber(t!.count(kind: kind, state: state)),
                      key: ValueKey((kind, state))),
                ),
              ),
          ],
        );

    return _Section(
      title: l.analyticsRequestsTitle,
      children: [
        if (t == null)
          _Unread(message: l.analyticsRequestsFailed, onRetry: onRetry)
        else ...[
          Table(
            columnWidths: const {0: FlexColumnWidth(1.6)},
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              TableRow(children: [
                const SizedBox.shrink(),
                head(l.analyticsBookings),
                head(l.analyticsVisits),
                head(l.analyticsTotal),
              ]),
              for (final s in RequestState.values) row(_stateLabel(l, s), s),
              row(l.analyticsTotal, null),
            ],
          ),
          Divider(height: 24, color: p.border),
          for (final (key, label, share) in [
            ('acceptance', l.analyticsAcceptanceRate, t.acceptanceRate),
            ('cancellation', l.analyticsCancellationRate, t.cancellationRate),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: MergeSemantics(
                child: Row(
                  children: [
                    Expanded(child: Text(label, style: TextStyle(fontSize: 14, color: p.textBody))),
                    const SizedBox(width: 8),
                    _Number(_rate(l, share), key: ValueKey(key), size: 14),
                  ],
                ),
              ),
            ),
          Text(l.analyticsRatesNote, style: TextStyle(fontSize: 14, color: p.textSecondary)),
        ],
      ],
    );
  }
}

/// How long the landlord takes to answer students, as the server worked it out.
class _Reply extends StatelessWidget {
  const _Reply({required this.time, required this.read, required this.onRetry});

  final ReplyTime? time;
  final bool read;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final note = TextStyle(fontSize: 14, color: p.textSecondary);
    final shown = time;
    return _Section(
      title: l.analyticsReplyTitle,
      children: [
        if (!read)
          _Unread(message: l.analyticsReplyFailed, onRetry: onRetry)
        else if (shown == null)
          Text(l.analyticsReplyTooFew(ReplyTime.minimumSamples), style: note)
        else ...[
          Text(replyTimeText(l, shown),
              key: const ValueKey('reply-time'),
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.textPrimary)),
          const SizedBox(height: 4),
          Text(l.analyticsReplyNote(shown.count), style: note),
        ],
      ],
    );
  }
}

class _Ratings extends StatelessWidget {
  const _Ratings({required this.figures, required this.reviewsRead, required this.onRetry});

  final ListingFigures figures;
  final bool reviewsRead;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final categories = figures.categories;
    return _Section(
      title: l.analyticsRatingTitle,
      children: [
        if (figures.rating != null) ...[
          Row(
            children: [
              const Icon(Icons.star_rounded, size: 20, color: Colors.amber),
              const SizedBox(width: 4),
              _Number(_score(figures.rating), key: const ValueKey('rating'), size: 20),
              const SizedBox(width: 6),
              Flexible(
                child: Text(l.reviewCountText(figures.reviewCount),
                    style: TextStyle(fontSize: 14, color: p.textSecondary)),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        if (!reviewsRead)
          _Unread(message: l.analyticsReviewsFailed, onRetry: onRetry)
        else if (categories != null)
          for (final e in categories.asLabelledMap().entries)
            _Bar(
              key: ValueKey('category-${e.key}'),
              label: reviewCategoryLabel(l, e.key),
              value: _score(e.value),
              fraction: e.value / 5,
            ),
        if (reviewsRead && categories == null)
          Text(l.analyticsNoReviews, style: TextStyle(fontSize: 14, color: p.textSecondary)),
      ],
    );
  }
}

String _dailyLabel(AppLocalizations l, DailyMetric m) => switch (m) {
      DailyMetric.views => l.analyticsViews,
      DailyMetric.saves => l.analyticsSaves,
      DailyMetric.requests => l.analyticsRequests,
      DailyMetric.accepted => l.bookingStatusAccepted,
    };

/// One of the daily figures over the last days, as a bar chart.
class _Daily extends StatelessWidget {
  const _Daily({
    required this.stats,
    required this.today,
    required this.days,
    required this.metric,
    required this.onDays,
    required this.onMetric,
    required this.onRetry,
  });

  /// Null when the figures could not be read.
  final List<DailyStats>? stats;
  final DateTime today;
  final int days;
  final DailyMetric metric;
  final ValueChanged<int> onDays;
  final ValueChanged<DailyMetric> onMetric;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final read = stats;
    final note = Text(l.analyticsDailyNote, style: TextStyle(fontSize: 14, color: p.textSecondary));
    if (read == null) {
      return _Section(
        title: l.analyticsDailyTitle,
        children: [_Unread(message: l.analyticsDailyFailed, onRetry: onRetry), note],
      );
    }
    final dates = lastDays(today, days);
    final values = [for (final s in dailySeries(read, today: today, days: days)) metric.of(s)];
    final total = values.fold<int>(0, (sum, v) => sum + v);
    final peak = values.fold<int>(0, (most, v) => v > most ? v : most);

    Widget pill(Key key, String label, bool selected, VoidCallback onTap) => Semantics(
          key: key,
          selected: selected,
          button: true,
          child: ChoicePill(
            label: label,
            selected: selected,
            onTap: onTap,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          ),
        );
    Widget figure(String label, int value, Key key) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: MergeSemantics(
            child: Row(
              children: [
                Expanded(child: Text(label, style: TextStyle(fontSize: 14, color: p.textBody))),
                const SizedBox(width: 8),
                _Number(formatNumber(value), key: key, size: 14),
              ],
            ),
          ),
        );

    return _Section(
      title: l.analyticsDailyTitle,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final n in dailyRanges)
              pill(ValueKey('range-$n'), l.analyticsDays(n), n == days, () => onDays(n)),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in DailyMetric.values)
              pill(ValueKey('daily-${m.name}'), _dailyLabel(l, m), m == metric, () => onMetric(m)),
          ],
        ),
        const SizedBox(height: 12),
        figure(l.analyticsDailyTotal, total, const ValueKey('daily-total')),
        figure(l.analyticsDailyPeak, peak, const ValueKey('daily-peak')),
        const SizedBox(height: 8),
        if (total == 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(l.analyticsDailyEmpty, style: TextStyle(fontSize: 14, color: p.textSecondary)),
          )
        else
          _BarChart(dates: dates, values: values),
        const SizedBox(height: 8),
        note,
      ],
    );
  }
}

/// One bar for each date, as tall as its value against the largest, with the first and last date
/// under them. Time runs from the start, so from the right in Arabic. A tap on a bar says its date
/// and value.
class _BarChart extends StatelessWidget {
  const _BarChart({required this.dates, required this.values});

  final List<DateTime> dates;
  final List<int> values;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final fractions = funnelFractions(values);
    String text(DateTime d) => dateText(l, DateTime(d.year, d.month, d.day).millisecondsSinceEpoch);
    final under = TextStyle(fontSize: 12, color: p.textSecondary);
    // Narrower gaps when there are many bars.
    final gap = dates.length > 45 ? 0.5 : 1.5;
    return Column(
      children: [
        Container(
          height: 120,
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.borderStrong))),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < dates.length; i++)
                Expanded(
                  child: Tooltip(
                    key: ValueKey('day-${dayId(dates[i])}'),
                    message: l.analyticsDayValue(text(dates[i]), formatNumber(values[i])),
                    triggerMode: TooltipTriggerMode.tap,
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: gap),
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: FractionallySizedBox(
                          widthFactor: 1,
                          // A day with anything at all can be seen.
                          heightFactor: values[i] == 0 ? 0 : fractions[i].clamp(0.03, 1).toDouble(),
                          child: const DecoratedBox(
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.vertical(top: Radius.circular(2)),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(text(dates.first), style: under)),
            const SizedBox(width: 8),
            Expanded(child: Text(text(dates.last), textAlign: TextAlign.end, style: under)),
          ],
        ),
      ],
    );
  }
}

/// One listing under the totals, with the figure the list is sorted by. It opens the listing's own page.
class _ListingCard extends StatelessWidget {
  const _ListingCard({required this.entry, required this.metric});

  final ListingAnalytics entry;
  final AnalyticsMetric metric;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final f = entry.figures;
    return Semantics(
      button: true,
      child: SurfaceCard(
        shadow: false,
        padding: const EdgeInsets.all(14),
        onTap: () => context.push(LandlordRoutes.analyticsOf(entry.listing.id)),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  UserText(entry.listing.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                  HiddenListingMark(listing: entry.listing, padding: const EdgeInsets.only(top: 4)),
                  const SizedBox(height: 4),
                  Text(
                      l.analyticsPropertySummary(
                        _count(f.views),
                        _count(f.saves),
                        _count(f.requests?.total),
                        _count(f.requests?.count(state: RequestState.accepted)),
                      ),
                      style: TextStyle(fontSize: 14, color: p.textSecondary)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(_metricLabel(l, metric),
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.primaryText)),
                      ),
                      const SizedBox(width: 8),
                      _Number(_metricValue(l, metric, f), key: ValueKey('sorted-${entry.listing.id}'), size: 14),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // Mirrors itself in right-to-left layouts.
            Icon(Icons.chevron_right_rounded, size: 18, color: p.textMuted),
          ],
        ),
      ),
    );
  }
}
