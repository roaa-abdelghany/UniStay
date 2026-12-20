import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import '../state/landlord_state.dart';
import '../widgets/reject_dialog.dart';

class BookingRequestsScreen extends StatefulWidget {
  const BookingRequestsScreen({super.key, this.target});

  /// The card to show, asked for when the page opens or while it is open. Booking requests at
  /// first when none is asked for.
  final RequestsTarget? target;

  @override
  State<BookingRequestsScreen> createState() => _BookingRequestsScreenState();
}

enum _ReqTab { needsAnswer, upcoming, history }

class _BookingRequestsScreenState extends State<BookingRequestsScreen> {
  BookingKind _kind = BookingKind.booking;
  _ReqTab _tab = _ReqTab.needsAnswer;

  /// The request a target asked for, followed live: it may be on no loaded page.
  Booking? _focus;
  StreamSubscription<Booking?>? _focusSub;

  @override
  void initState() {
    super.initState();
    final target = widget.target;
    if (target != null) _show(target);
  }

  @override
  void didUpdateWidget(covariant BookingRequestsScreen old) {
    super.didUpdateWidget(old);
    // The tab stays mounted: only a new request moves it, not a rebuild with the old one.
    final target = widget.target;
    if (target != null && !identical(target, old.target)) _show(target);
  }

  @override
  void dispose() {
    _focusSub?.cancel();
    super.dispose();
  }

  void _show(RequestsTarget target) {
    _kind = target.kind;
    _focusSub?.cancel();
    _focusSub = null;
    final focus = _focus = target.focus;
    if (focus == null) return;
    final today = isoDate(DateTime.now());
    _tab = focus.status == BookingStatus.pending && !focus.isExpired(today)
        ? _ReqTab.needsAnswer
        : (focus.isUpcoming(today) ? _ReqTab.upcoming : _ReqTab.history);
    _focusSub = context.services.bookings.watchById(focus.id).listen(
      (b) {
        if (mounted) setState(() => _focus = b);
      },
      // The copy it opened with stays.
      onError: (Object _) {},
    );
  }

  Future<void> _update(Booking b, BookingStatus status, {RejectAnswer? why}) async {
    final me = context.read<SessionCubit>().state.profile;
    if (me == null) return;
    try {
      await context.services.actions.updateBookingStatus(
        me: me,
        booking: b,
        status: status,
        rejectReason: why?.reason,
        rejectNote: why?.note,
      );
      if (mounted) showToast(context, context.l10n.bookingUpdatedTo(status.localized(context.l10n)));
    } on AppFailure catch (e) {
      if (mounted) showToast(context, failureText(context.l10n, e), ToastType.error);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.landlordRequestUpdateFailed, ToastType.error);
    }
  }

  /// Asks first: the student is told the request was cancelled. Either party may cancel (rules).
  Future<void> _cancel(Booking b) async {
    final l = context.l10n;
    final ok = await showConfirmDialog(
      context,
      title: l.landlordCancelRequestTitle,
      message: l.landlordCancelRequestBody,
      confirmLabel: l.landlordCancelRequestAction,
      danger: true,
    );
    if (ok && mounted) await _update(b, BookingStatus.cancelled);
  }

  /// Asks first, and for an optional reason the student will see: a rejected request cannot be reopened.
  Future<void> _reject(Booking b) async {
    final answer = await showRejectDialog(context);
    if (answer != null && mounted) await _update(b, BookingStatus.rejected, why: answer);
  }

  void _chat(Booking b) {
    final me = context.read<SessionCubit>().state.profile;
    if (me == null) return;
    context.push(
      SharedRoutes.chat,
      extra: ChatArgs(
        threadId: ChatMessage.threadIdFor(b.propertyId, me.id, b.studentId),
        propertyId: b.propertyId,
        propertyTitle: b.propertyTitle,
        peerId: b.studentId,
        // Empty for a deleted student: the chat then offers no reply.
        peerName: b.studentName,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    // The requests waiting for an answer have their own pages; the others are among the newest requests.
    final all = context.watch<LandlordBookingsCubit>().state;
    final waiting = context.watch<LandlordPendingCubit>().state;
    final blockedPeople = context.watch<BlockedCubit>();
    final blocked = blockedPeople.ids;
    final today = isoDate(DateTime.now());
    bool needsAnswer(Booking b) => b.status == BookingStatus.pending && !b.isExpired(today);

    final byId = {for (final b in all.items) b.id: b};
    for (final b in waiting.items) {
      byId.putIfAbsent(b.id, () => b);
    }
    final focus = _focus;
    if (focus != null) byId.putIfAbsent(focus.id, () => focus);
    // A blocked student's requests are closed, except accepted ones the landlord can still cancel.
    final loaded = byId.values
        .where((b) => !blocked.contains(b.studentId) || b.status == BookingStatus.accepted)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    ({String waiting, String total}) countsOf(BookingKind kind) {
      // Who is blocked decides what counts.
      if (blockedPeople.state.loading) return (waiting: '…', total: '…');
      final ofKind = loaded.where((b) => b.kind == kind);
      return (
        waiting: liveCount(ofKind.where(needsAnswer).length, waiting, also: all),
        total: liveCount(ofKind.length, all),
      );
    }

    final reqs = loaded.where((b) {
      if (b.kind != _kind) return false;
      return switch (_tab) {
        _ReqTab.needsAnswer => needsAnswer(b),
        // What still needs an answer has its own tab.
        _ReqTab.upcoming => b.status == BookingStatus.accepted && b.isUpcoming(today),
        _ReqTab.history => !b.isUpcoming(today),
      };
    }).toList();
    // The request asked for comes first.
    final at = reqs.indexWhere((b) => b.id == focus?.id);
    if (at > 0) reqs.insert(0, reqs.removeAt(at));

    // The list this tab reads further pages of, and whether the tab already has everything it can show.
    final forAnswers = _tab == _ReqTab.needsAnswer;
    final source = forAnswers ? waiting : all;
    final complete = all.isComplete || (forAnswers && waiting.isComplete);
    final failed = !complete && source.error != null;
    void retry() {
      context.read<LandlordBookingsCubit>().retry();
      context.read<LandlordPendingCubit>().retry();
    }

    final labels = {
      _ReqTab.needsAnswer: l.requestsNeedsAnswer,
      _ReqTab.upcoming: l.bookingsUpcoming,
      _ReqTab.history: l.bookingsHistory,
    };

    return Scaffold(
      backgroundColor: p.background,
      appBar: TitleHeader(title: l.landlordRequestsTitle),
      body: RequestsView(
        header: [
          RequestKindCards(selected: _kind, onSelected: (k) => setState(() => _kind = k), countsOf: countsOf),
          const SizedBox(height: 12),
          SegmentedTabs<_ReqTab>(
            value: _tab,
            options: _ReqTab.values,
            labelOf: (t) => labels[t]!,
            onChanged: (t) => setState(() => _tab = t),
            height: 34,
          ),
        ],
        view: (_kind, _tab),
        footer: [
          if (!complete && source.hasMore)
            LoadMoreButton(
              onPressed: forAnswers
                  ? context.read<LandlordPendingCubit>().loadMore
                  : context.read<LandlordBookingsCubit>().loadMore,
            )
          else if (!complete && source.loading && reqs.isNotEmpty)
            const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator())),
          const BlockedPeopleRow(),
        ],
        children: [
          if (failed && reqs.isNotEmpty) LoadFailedRow(message: l.requestsLoadFailed, onRetry: retry),
          if (failed && reqs.isEmpty)
            ErrorState(title: l.requestsLoadFailed, retryLabel: l.commonRetry, onRetry: retry),
          if (reqs.isEmpty && !complete && source.loading)
            LoadingState(label: l.commonLoadingDots)
          else if (reqs.isEmpty && !failed)
            EmptyState(
              icon: Icons.assignment_outlined,
              // With pages still unread, nothing here does not mean there is nothing.
              title: complete ? l.landlordNoRequestsInView : l.requestsNoneLoadedYet,
            ),
          for (final b in reqs)
            Padding(
              key: ValueKey(b.id),
              padding: const EdgeInsets.only(bottom: 12),
              child: b.id == focus?.id ? RequestHighlight(child: _card(b, today)) : _card(b, today),
            ),
        ],
      ),
    );
  }

  /// The student's number is for an accepted request: before that, the chat is the way to reach them.
  bool _phoneShown(Booking b) => b.status == BookingStatus.accepted;

  /// The student's name (and phone, when the request carries one). It opens their profile, unless
  /// their account is deleted or the landlord blocked them.
  Widget _studentLine(Booking b) {
    final p = context.palette;
    final l = context.l10n;
    final opens = b.studentId.isNotEmpty &&
        b.studentName.trim().isNotEmpty &&
        !context.read<BlockedCubit>().ids.contains(b.studentId);
    final line = Text.rich(
      TextSpan(
        style: TextStyle(fontSize: 14, color: p.textSecondary),
        children: [
          TextSpan(text: l.landlordStudentPrefix),
          TextSpan(
              text: context.inSentence(personNameText(l, b.studentName)),
              style: TextStyle(fontWeight: FontWeight.w700, color: opens ? p.primaryText : null)),
          if (b.studentPhone.isNotEmpty && _phoneShown(b))
            TextSpan(text: ' (${context.inSentence(b.studentPhone)})'),
        ],
      ),
    );
    if (!opens) return line;
    return Tooltip(
      message: l.studentProfileOpen,
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: () => context.push(LandlordRoutes.student(b.studentId)),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: line),
                // Mirrors itself in right-to-left layouts.
                Icon(Icons.chevron_right_rounded, size: 18, color: p.primaryText),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(Booking b, String today) {
    final p = context.palette;
    return SurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text((b.isVisit ? context.l10n.landlordVisitRequest : context.l10n.landlordBookingRequest).toUpperCase(),
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700, color: p.primaryText)),
                    UserText(b.propertyTitle,
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                    const SizedBox(height: 2),
                    _studentLine(b),
                    if (b.studentVerified) ...[
                      const SizedBox(height: 4),
                      Pill(
                        label: context.l10n.profileVerifiedStudent,
                        icon: Icons.verified_rounded,
                        background: p.primarySoft,
                        foreground: p.primaryText,
                      ),
                    ],
                    const SizedBox(height: 2),
                    BookingWhenLine(booking: b),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // A third of the screen at most, so that a long status wraps.
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.32),
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  BookingStatusBadge(
                      status: b.status,
                      expired: b.isExpired(today),
                      label: b.isExpired(today)
                          ? context.l10n.bookingStatusExpired
                          : b.status.localized(context.l10n)),
                  const SizedBox(height: 6),
                  // Away from the answer buttons, which need the card's width.
                  if (b.studentId.isNotEmpty)
                    CircleIconBtn(
                      icon: Icons.block_rounded,
                      tooltip: context.l10n.blockAction,
                      size: 32,
                      iconSize: 16,
                      foreground: p.textSecondary,
                      onPressed: () => confirmBlock(context,
                          userId: b.studentId, name: b.studentName),
                    ),
                ],
                ),
              ),
            ],
          ),
          if (b.notes.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: p.surfaceMuted, borderRadius: BorderRadius.circular(12)),
              child: UserText('"${b.notes}"', style: TextStyle(fontSize: 14, color: p.textBody)),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              if (b.status == BookingStatus.pending) ...[
                // A past request can only be rejected: the rules refuse accepting it.
                if (!b.isExpired(today)) ...[
                  Expanded(
                    child: SmallButton(
                      label: context.l10n.commonAccept,
                      expand: true,
                      onPressed: () => _update(b, BookingStatus.accepted),
                      background: AppColors.emerald700,
                      foreground: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: SmallButton(
                    label: context.l10n.commonReject,
                    expand: true,
                    onPressed: () => _reject(b),
                    background: p.dangerSoft,
                    foreground: p.dangerText,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.3),
                child: SmallButton(
                  label: context.l10n.commonChat,
                  onPressed: () => _chat(b),
                  background: Colors.transparent,
                  foreground: p.primaryText,
                  border: p.primaryText,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                ),
              ),
            ],
          ),
          if (b.status == BookingStatus.pending || b.status == BookingStatus.accepted)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: () => _cancel(b),
                child: Text(context.l10n.landlordCancelRequestAction,
                    style: TextStyle(color: p.dangerText)),
              ),
            ),
          if (_phoneShown(b) && b.studentPhone.isNotEmpty) ...[
            const SizedBox(height: 8),
            PhoneButtons(
              phone: b.studentPhone,
              message: context.l10n.landlordStudentWhatsAppMessage(b.propertyTitle),
            ),
          ],
          RequestActions(booking: b),
        ],
      ),
    );
  }
}
