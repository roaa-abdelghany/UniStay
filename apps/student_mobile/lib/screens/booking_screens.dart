import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import '../state/learning_cubit.dart';
import '../state/student_state.dart';
import '../widgets/browsable_listings.dart';

/// Tappable date field that opens the platform date picker.
class DateField extends StatelessWidget {
  const DateField({super.key, required this.value, required this.onChanged, this.label, this.compact = false});
  final String value;
  final ValueChanged<String> onChanged;
  final String? label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final field = Material(
      color: p.surfaceMuted,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: p.borderStrong),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () async {
          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          final lastDay = today.add(const Duration(days: 365));
          // showDatePicker asserts when the initial date is outside [first, last].
          final current = parseIsoDate(value);
          final initial = current.isBefore(today) ? today : (current.isAfter(lastDay) ? lastDay : current);
          final picked = await showDatePicker(
            context: context,
            initialDate: initial,
            firstDate: today,
            lastDate: lastDay,
          );
          if (picked != null) onChanged(isoDate(picked));
        },
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 16, vertical: compact ? 11 : 14),
          child: Row(
            children: [
              Expanded(
                child: Text(isoDateText(context.l10n, value),
                    style: TextStyle(fontSize: 14, color: p.textPrimary)),
              ),
              Icon(Icons.calendar_today_outlined, size: 16, color: p.textSecondary),
            ],
          ),
        ),
      ),
    );
    if (label == null) return field;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [FieldLabel(label!), field]);
  }
}

String _defaultDate(int daysAhead) => isoDate(DateTime.now().add(Duration(days: daysAhead)));

class BookingScreen extends StatefulWidget {
  const BookingScreen({super.key, required this.propertyId});
  final String propertyId;

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  BookingKind _kind = BookingKind.visit;
  String _date = _defaultDate(3);
  String _slot = '11:00 AM';
  int _duration = 9;
  final _notes = TextEditingController();
  bool _busy = false;
  late Stream<Property?> _listing = context.services.properties.watchById(widget.propertyId);

  /// The note is kept on this device, for this account and listing, until the request is sent.
  late final LocalStore _store = context.services.local;
  late final String? _uid = context.read<SessionCubit>().state.profile?.id;
  late final String _draftKind = LocalStore.bookingDraft(widget.propertyId);

  /// The note as last kept or restored; null until either happens.
  String? _keptNotes;
  bool _sent = false;

  @override
  void initState() {
    super.initState();
    _notes.addListener(_keepNotes);
    unawaited(_restoreNotes());
  }

  Future<void> _restoreNotes() async {
    final uid = _uid;
    if (uid == null) return;
    final notes = (await _store.read(uid, _draftKind))?['notes'];
    // What the student has typed meanwhile stands.
    if (!mounted || _keptNotes != null || notes is! String) return;
    _keptNotes = notes;
    _notes.text = notes;
  }

  void _keepNotes() {
    final uid = _uid;
    final text = _notes.text;
    // The controller also reports a moved cursor, which must not renew the draft.
    if (uid == null || _sent || text == (_keptNotes ?? '')) return;
    _keptNotes = text;
    unawaited(text.trim().isEmpty ? _store.remove(uid, _draftKind) : _store.write(uid, _draftKind, {'notes': text}));
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit(Property prop) async {
    final me = context.read<SessionCubit>().state.profile;
    if (me == null) return;
    // Taken now: the form may be gone when the request has been sent.
    final store = _store;
    final learning = context.read<LearningCubit?>();
    setState(() => _busy = true);
    try {
      await context.services.actions.createBooking(
        me: me,
        property: prop,
        kind: _kind,
        date: _date,
        timeSlot: _kind == BookingKind.visit ? _slot : Booking.moveInSlot,
        durationMonths: _kind == BookingKind.booking ? _duration : null,
        notes: _notes.text,
        existing: context.read<StudentBookingsCubit>().state.items,
      );
      // Sent, even when the student has left the form meanwhile.
      _sent = true;
      unawaited(store.remove(me.id, _draftKind));
      unawaited(learning?.record(LearnedAction.requested, prop.id, listing: prop));
      if (!mounted) return;
      showToast(context,
          _kind == BookingKind.visit ? context.l10n.bookingVisitScheduled : context.l10n.bookingRequestSent);
      context.pushReplacement(StudentRoutes.myBookingsOf(_kind));
    } on AppFailure catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showToast(context, failureText(context.l10n, e), ToastType.error);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        showToast(context, context.l10n.bookingSendFailed, ToastType.error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // Watched (not just read) so the cubit starts loading now; submit checks these bookings for duplicates.
    context.watch<StudentBookingsCubit>();
    final isVisit = _kind == BookingKind.visit;

    return StreamBuilder<Property?>(
      stream: _listing,
      builder: (context, snap) {
        final prop = snap.data;
        final loading = snap.connectionState == ConnectionState.waiting;
        // Reached by link: the rules refuse a request to a blocked landlord.
        final block = prop == null ? null : blockOnLandlord(context, prop);
        return Scaffold(
      backgroundColor: p.surface,
      appBar: SubHeader(title: context.l10n.bookingTitle),
      body: prop == null
          ? (loading
              ? LoadingState(label: context.l10n.commonLoadingDots)
              : snap.hasError
              ? PageState(
                  child: ErrorState(
                    title: context.l10n.listingLoadFailed,
                    retryLabel: context.l10n.commonRetry,
                    onRetry: () => setState(() {
                      _listing = context.services.properties.watchById(widget.propertyId);
                    }),
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.all(16),
                  child: EmptyState(icon: Icons.home_work_outlined, title: context.l10n.listingNoLongerAvailable),
                ))
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: p.surfaceMuted, borderRadius: BorderRadius.circular(16)),
                  child: Row(
                    children: [
                      NetImage(url: prop.coverPhoto, width: 64, height: 64, radius: 12),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            UserText(prop.title,
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                            UserText(prop.address, style: TextStyle(fontSize: 14, color: p.textSecondary)),
                            const SizedBox(height: 2),
                            Text(context.l10n.priceMonthly(formatEgp(prop.monthlyRent)),
                                style: TextStyle(
                                    fontSize: 14, fontWeight: FontWeight.w700, color: p.primaryText)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                SegmentedTabs<BookingKind>(
                  value: _kind,
                  options: const [BookingKind.visit, BookingKind.booking],
                  labelOf: (k) => k == BookingKind.visit ? context.l10n.bookingKindVisit : context.l10n.bookingKindBooking,
                  onChanged: (k) => setState(() => _kind = k),
                ),
                const SizedBox(height: 20),
                DateField(
                  label: isVisit ? context.l10n.bookingPreferredDate : context.l10n.bookingMoveInDate,
                  value: _date,
                  onChanged: (d) => setState(() => _date = d),
                ),
                const SizedBox(height: 20),
                if (isVisit) ...[
                  FieldLabel(context.l10n.bookingSelectSlot, bottom: 8),
                  // A wrapping run, not fixed-size cells: the labels (Arabic too) keep their full width on 360px screens.
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final slot in Catalog.visitTimeSlots)
                        ChoicePill(
                          label: timeSlotLabel(context.l10n, slot),
                          selected: _slot == slot,
                          radius: 12,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                          onTap: () => setState(() => _slot = slot),
                        ),
                    ],
                  ),
                ] else
                  UniDropdown<int>(
                    label: context.l10n.bookingStayDuration,
                    value: _duration,
                    items: [for (final d in Catalog.stayDurations) d.months],
                    labelOf: (m) => stayDurationLabel(
                        context.l10n, m, Catalog.stayDurations.firstWhere((d) => d.months == m).label),
                    onChanged: (m) => setState(() => _duration = m),
                  ),
                const SizedBox(height: 20),
                UniTextField(
                  controller: _notes,
                  label: context.l10n.bookingNotesLabel,
                  hint: context.l10n.bookingNotesHint,
                  maxLines: 3,
                  minLines: 3,
                  fontSize: 14,
                  maxLength: 1000,
                ),
                const SizedBox(height: 20),
                if (block == null && !prop.hiddenFromStudents) const ApprovalBanner(),
                if (block != null)
                  BlockedLandlordNotice(block: block, screen: context)
                else if (prop.hiddenFromStudents)
                  const NotAvailableNotice()
                else
                  PrimaryButton(
                    label: prop.availability == AvailabilityStatus.fullyBooked
                        ? context.l10n.bookingFullyBooked
                        : (isVisit ? context.l10n.bookingConfirmVisit : context.l10n.bookingSubmit),
                    loading: _busy,
                    fontSize: 14,
                    onPressed: prop.availability == AvailabilityStatus.fullyBooked ? null : () => _submit(prop),
                  ),
              ],
            ),
    );
      },
    );
  }
}

class MyBookingsScreen extends StatefulWidget {
  const MyBookingsScreen({super.key, this.kind = BookingKind.booking, this.focusId});

  /// The card selected when the screen opens.
  final BookingKind kind;

  /// A request to show first, framed, in the view it belongs to.
  final String? focusId;

  @override
  State<MyBookingsScreen> createState() => _MyBookingsScreenState();
}

class _MyBookingsScreenState extends State<MyBookingsScreen> {
  late BookingKind _kind = widget.kind;
  bool _upcoming = true;

  /// The [MyBookingsScreen.focusId] whose view has been chosen: only once, so that the student can
  /// move on from it.
  String? _focused;

  /// The request [MyBookingsScreen.focusId] names, followed live: it may be older than the loaded ones.
  Booking? _followed;
  StreamSubscription<Booking?>? _followSub;

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(covariant MyBookingsScreen old) {
    super.didUpdateWidget(old);
    if (widget.focusId != old.focusId) _follow();
  }

  @override
  void dispose() {
    _followSub?.cancel();
    super.dispose();
  }

  void _follow() {
    _followSub?.cancel();
    _followSub = null;
    _followed = null;
    final id = widget.focusId;
    if (id == null) return;
    _followSub = context.services.bookings.watchById(id).listen(
      (b) {
        if (mounted) setState(() => _followed = b);
      },
      // One that cannot be read is simply not added to the list.
      onError: (Object _) {},
    );
  }

  Future<void> _update(Booking b, BookingStatus status, {String? date, String? time}) async {
    final me = context.read<SessionCubit>().state.profile;
    if (me == null) return;
    try {
      await context.services.actions
          .updateBookingStatus(me: me, booking: b, status: status, date: date, timeSlot: time);
      if (mounted) showToast(context, context.l10n.bookingUpdatedTo(status.localized(context.l10n)));
    } on AppFailure catch (e) {
      if (mounted) showToast(context, failureText(context.l10n, e), ToastType.error);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.bookingUpdateFailed, ToastType.error);
    }
  }

  void _reschedule(Booking b) {
    var date = b.date;
    var time = Catalog.visitTimeSlots.contains(b.timeSlot) ? b.timeSlot : Catalog.visitTimeSlots[3];
    showModalCard<void>(
      context,
      title: b.isVisit ? context.l10n.rescheduleTitleVisit : context.l10n.rescheduleTitleBooking,
      builder: (sheet) => StatefulBuilder(
        // Scrolls where large text does not fit the sheet.
        builder: (sheet, setSheet) => SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DateField(
                  label: context.l10n.rescheduleNewDate,
                  value: date,
                  compact: true,
                  onChanged: (d) => setSheet(() => date = d)),
              const SizedBox(height: 16),
              // Move-in requests have no visit time: only the date changes.
              if (b.isVisit) ...[
                UniDropdown<String>(
                  label: context.l10n.rescheduleNewSlot,
                  value: time,
                  items: Catalog.visitTimeSlots,
                  labelOf: (s) => timeSlotLabel(context.l10n, s),
                  fontSize: 14,
                  dense: true,
                  onChanged: (s) => setSheet(() => time = s),
                ),
                const SizedBox(height: 16),
              ],
              Row(
                children: [
                  Expanded(
                    child: SmallButton(
                      label: context.l10n.commonCancel,
                      expand: true,
                      onPressed: () => Navigator.of(sheet).pop(),
                      background: context.palette.chip,
                      foreground: context.palette.textBody,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SmallButton(
                      label: context.l10n.rescheduleSave,
                      expand: true,
                      onPressed: () {
                        Navigator.of(sheet).pop();
                        _update(b, BookingStatus.pending, date: date, time: b.isVisit ? time : Booking.moveInSlot);
                      },
                      background: AppColors.primary,
                      foreground: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                  ),
                ],
              ),
            ],
            ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final live = context.watch<StudentBookingsCubit>().state;
    final today = isoDate(DateTime.now());
    bool isWaiting(Booking b) => b.status == BookingStatus.pending && !b.isExpired(today);
    final focusId = widget.focusId;
    final followed = _followed;
    final me = context.watch<SessionCubit>().state.profile?.id;
    // The loaded requests, and the one asked for when it is not among them.
    final all = [
      ...live.items,
      if (followed != null && followed.studentId == me && live.items.every((b) => b.id != followed.id)) followed,
    ];
    if (focusId != null && focusId != _focused) {
      final focus = all.where((b) => b.id == focusId).firstOrNull;
      if (focus != null) {
        _focused = focusId;
        _kind = focus.kind;
        _upcoming = focus.isUpcoming(today);
      }
    }
    final inView = all.where((b) => b.kind == _kind && b.isUpcoming(today) == _upcoming).toList();
    // The request asked for comes first, then those still waiting for the landlord's answer.
    final rest = inView.where((b) => b.id != focusId);
    final shown = [
      ...inView.where((b) => b.id == focusId),
      ...rest.where(isWaiting),
      ...rest.where((b) => !isWaiting(b)),
    ];

    ({String waiting, String total}) countsOf(BookingKind kind) {
      final ofKind = all.where((b) => b.kind == kind);
      return (waiting: liveCount(ofKind.where(isWaiting).length, live), total: liveCount(ofKind.length, live));
    }

    return Scaffold(
      backgroundColor: p.background,
      appBar: SubHeader(title: l.profileMyBookings),
      body: RequestsView(
        header: [
          RequestKindCards(selected: _kind, onSelected: (k) => setState(() => _kind = k), countsOf: countsOf),
          const SizedBox(height: 12),
          SegmentedTabs<bool>(
            value: _upcoming,
            options: const [true, false],
            labelOf: (u) => u ? l.bookingsUpcoming : l.bookingsHistory,
            onChanged: (u) => setState(() => _upcoming = u),
            height: 34,
          ),
        ],
        view: (_kind, _upcoming),
        children: [
          if (live.error != null && shown.isNotEmpty)
            LoadFailedRow(
                message: l.requestsLoadFailed, onRetry: context.read<StudentBookingsCubit>().retry),
          if (live.error != null && shown.isEmpty)
            ErrorState(
              title: l.requestsLoadFailed,
              retryLabel: l.commonRetry,
              onRetry: context.read<StudentBookingsCubit>().retry,
            )
          else if (shown.isEmpty && live.loading)
            LoadingState(label: l.commonLoadingDots)
          // A list that could not be read says only that, not that it is empty.
          else if (shown.isEmpty)
            EmptyState(
              icon: Icons.calendar_today_outlined,
              title: _upcoming ? l.bookingsEmptyUpcoming : l.bookingsEmptyHistory,
            ),
          for (final b in shown)
            Padding(
              key: ValueKey(b.id),
              padding: const EdgeInsets.only(bottom: 12),
              child: b.id == focusId ? RequestHighlight(child: _card(b, today)) : _card(b, today),
            ),
          if (live.hasMore) LoadMoreButton(onPressed: context.read<StudentBookingsCubit>().loadMore),
        ],
      ),
    );
  }

  Widget _card(Booking b, String today) {
    final p = context.palette;
    return SurfaceCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NetImage(url: b.propertyPhoto, width: 64, height: 64, radius: 12),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The status moves under the kind where both do not fit.
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 8,
                        children: [
                          Text(
                            (b.isVisit ? context.l10n.bookingTypeVisit : context.l10n.bookingTypeRequest)
                                .toUpperCase(),
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.primaryText),
                          ),
                          BookingStatusBadge(
                              status: b.status,
                              expired: b.isExpired(today),
                              label: b.isExpired(today)
                                  ? context.l10n.bookingStatusExpired
                                  : b.status.localized(context.l10n)),
                        ],
                      ),
                    ),
                    UserText(b.propertyTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                    const SizedBox(height: 2),
                    BookingWhenLine(booking: b),
                    if (b.status == BookingStatus.rejected && b.rejectReason.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(context.l10n.rejectReasonShown(rejectReasonLabel(context.l10n, b.rejectReason)),
                          key: const Key('reject-reason-shown'),
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.textBody)),
                      if (b.rejectNote.isNotEmpty)
                        UserText(b.rejectNote, style: TextStyle(fontSize: 13, color: p.textSecondary)),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (_upcoming && b.status.isActive) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                // A stay that has started can only be cancelled: the rules refuse moving a
                // request whose date has passed.
                if (b.date.compareTo(today) >= 0) ...[
                  Expanded(
                    child: SmallButton(
                      label: context.l10n.bookingReschedule,
                      expand: true,
                      onPressed: () => _reschedule(b),
                      background: Colors.transparent,
                      foreground: p.textBody,
                      border: p.borderStrong,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: SmallButton(
                    label: context.l10n.commonCancel,
                    expand: true,
                    onPressed: () async {
                      final ok = await showConfirmDialog(
                        context,
                        title: b.isVisit
                            ? context.l10n.bookingCancelTitleVisit
                            : context.l10n.bookingCancelTitleBooking,
                        message: context.l10n.bookingCancelMessage(
                            b.isVisit ? context.l10n.bookingKindVisitLower : context.l10n.bookingKindBookingLower,
                            context.inSentence(b.propertyTitle),
                            isoDateText(context.l10n, b.date)),
                        confirmLabel: b.isVisit
                            ? context.l10n.bookingCancelTitleVisit
                            : context.l10n.bookingCancelTitleBooking,
                        danger: true,
                      );
                      if (ok) _update(b, BookingStatus.cancelled);
                    },
                    background: p.dangerSoft,
                    foreground: p.dangerText,
                  ),
                ),
              ],
            ),
          ],
          RequestActions(booking: b),
        ],
      ),
    );
  }
}
