// What the student's "My Bookings & Visits" and the landlord's "Requests" have in common.
import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// The two cards that choose between booking and visit requests, each with the number waiting for an
/// answer and the total.
class RequestKindCards extends StatelessWidget {
  const RequestKindCards({super.key, required this.selected, required this.onSelected, required this.countsOf});

  final BookingKind selected;
  final ValueChanged<BookingKind> onSelected;

  /// The counts as text (see `liveCount`): a list that is not whole has no exact number.
  final ({String waiting, String total}) Function(BookingKind kind) countsOf;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    Widget card(BookingKind kind) {
      final counts = countsOf(kind);
      final visit = kind == BookingKind.visit;
      return Expanded(
        child: SelectCard(
          key: ValueKey(kind),
          icon: visit ? Icons.calendar_today_outlined : Icons.bed_outlined,
          title: visit ? l.requestKindVisits : l.requestKindBookings,
          highlight: l.requestsWaiting(counts.waiting),
          caption: l.requestsTotal(counts.total),
          selected: selected == kind,
          onTap: () => onSelected(kind),
        ),
      );
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [card(BookingKind.booking), const SizedBox(width: 12), card(BookingKind.visit)],
      ),
    );
  }
}

/// A requests page: [header] (the cards and the tabs), then the [children] of the chosen view, which
/// fade in whenever [view] changes, then the [footer].
class RequestsView extends StatelessWidget {
  const RequestsView({
    super.key,
    required this.header,
    required this.view,
    required this.children,
    this.footer = const [],
  });

  final List<Widget> header;

  /// Identifies what [children] show.
  final Object view;
  final List<Widget> children;
  final List<Widget> footer;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverList.list(children: header),
        ),
        TweenAnimationBuilder<double>(
          key: ValueKey(view),
          tween: Tween(begin: 0, end: 1),
          duration: still ? Duration.zero : const Duration(milliseconds: 200),
          builder: (_, opacity, sliver) => SliverOpacity(opacity: opacity, sliver: sliver),
          child: SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList.list(children: children),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          sliver: SliverList.list(children: footer),
        ),
      ],
    );
  }
}

/// Frames the request a notification was about.
class RequestHighlight extends StatelessWidget {
  const RequestHighlight({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: true,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.primary, width: 2),
            borderRadius: BorderRadius.circular(16),
          ),
          child: child,
        ),
      );
}

/// The date, time and (for a move-in) length of a request. Wraps on narrow screens.
class BookingWhenLine extends StatelessWidget {
  const BookingWhenLine({super.key, required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final color = context.palette.textSecondary;
    final date = isoDateText(l, booking.date);
    final time = timeSlotLabel(l, booking.timeSlot);
    final months = booking.durationMonths;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(Icons.calendar_today_outlined, size: 12, color: color),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            months == null ? l.bookingWhen(date, time) : l.bookingWhenMonths(date, time, months),
            style: TextStyle(fontSize: 14, color: color),
          ),
        ),
      ],
    );
  }
}
