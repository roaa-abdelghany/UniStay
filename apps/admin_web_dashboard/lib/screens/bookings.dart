import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../widgets/admin_ui.dart';

/// Every booking and visit request. Administrators can remove abusive ones.
class BookingsScreen extends StatefulWidget {
  const BookingsScreen({super.key, required this.services, required this.adminId});

  final UniStayServices services;
  final String adminId;

  @override
  State<BookingsScreen> createState() => _BookingsScreenState();
}

class _BookingsScreenState extends State<BookingsScreen> {
  static const _pageSize = 200;

  var _limit = _pageSize;
  List<Booking>? _bookings;

  /// Landlord names by uid, for showing who a request went to.
  Map<String, String> _names = const {};
  bool _failed = false;
  bool _loading = false;
  String _query = '';
  BookingKind? _kind;
  BookingStatus? _status;
  final _busy = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _failed = false;
      _loading = true;
    });
    try {
      final bookings = await widget.services.admin.bookings(limit: _limit);
      var names = _names;
      try {
        // Only the landlords shown, and each of them once.
        final unknown = {
          for (final b in bookings)
            if (!names.containsKey(b.landlordId)) b.landlordId,
        };
        if (unknown.isNotEmpty) {
          final found = await widget.services.admin.names(unknown);
          // One without a profile is remembered as nameless, so that it is not asked for again.
          names = {...names, for (final id in unknown) id: found[id] ?? ''};
        }
      } catch (_) {
        // The list is still useful without names.
      }
      if (mounted) {
        setState(() {
          _bookings = bookings;
          _names = names;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _delete(Booking booking) async {
    final l = context.l10n;
    final confirmed = await showConfirmDialog(
      context,
      title: l.adminDeleteBookingTitle,
      message: l.adminDeleteBookingMessage,
      confirmLabel: l.commonDelete,
      danger: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy.add(booking.id));
    try {
      await widget.services.admin.deleteBooking(booking, adminId: widget.adminId);
      if (!mounted) return;
      setState(() => _bookings = _bookings?.where((b) => b.id != booking.id).toList());
      showToast(context, context.l10n.adminBookingDeleted);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.adminActionFailed, ToastType.error);
    } finally {
      if (mounted) setState(() => _busy.remove(booking.id));
    }
  }

  String _kindLabel(AppLocalizations l, BookingKind kind) =>
      kind == BookingKind.visit ? l.adminKindVisit : l.adminKindBooking;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final all = _bookings;
    if (_failed) {
      return PageState(
        child: ErrorState(title: l.adminBookingsLoadFailed, retryLabel: l.commonTryAgain, onRetry: _load),
      );
    }
    if (all == null) return LoadingState(label: l.commonLoadingDots);
    final shown = [
      for (final b in all)
        if ((_kind == null || b.kind == _kind) &&
            (_status == null || b.status == _status) &&
            matchesQuery(_query, [b.propertyTitle, b.studentName, _names[b.landlordId] ?? '']))
          b,
    ];
    final more = all.length >= _limit;
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: shown.length + 2,
      itemBuilder: (context, i) {
        if (i == 0) {
          return AdminBody(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AdminHeader(
                  text: l.adminBookingsSubtitle,
                  actions: [
                    IconButton(icon: const Icon(Icons.refresh), tooltip: l.commonRefresh, onPressed: _load),
                  ],
                ),
                const SizedBox(height: 8),
                AdminSearchField(hint: l.adminSearchBookings, onChanged: (v) => setState(() => _query = v)),
                const SizedBox(height: 10),
                FilterPills<BookingKind?>(
                  selected: _kind,
                  onSelected: (k) => setState(() => _kind = k),
                  options: [
                    (null, l.commonAll),
                    for (final k in BookingKind.values) (k, _kindLabel(l, k)),
                  ],
                ),
                const SizedBox(height: 8),
                FilterPills<BookingStatus?>(
                  selected: _status,
                  onSelected: (s) => setState(() => _status = s),
                  options: [
                    (null, l.commonAll),
                    for (final s in BookingStatus.values) (s, s.localized(l)),
                  ],
                ),
                const SizedBox(height: 12),
                if (shown.isEmpty) EmptyState(icon: Icons.event_note_outlined, title: l.adminNoBookings),
              ],
            ),
          );
        }
        if (i == shown.length + 1) {
          if (_loading) {
            return const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()));
          }
          if (!more) return const SizedBox.shrink();
          return Center(
            child: SmallButton(
              label: l.commonLoadMore,
              onPressed: () {
                _limit += _pageSize;
                _load();
              },
              background: AppColors.primary,
              foreground: Colors.white,
            ),
          );
        }
        final b = shown[i - 1];
        final p = context.palette;
        final muted = TextStyle(fontSize: 14, color: p.textSecondary);
        return AdminBody(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SurfaceCard(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            UserText(b.propertyTitle,
                                style: TextStyle(fontWeight: FontWeight.w700, color: p.textPrimary)),
                            NeutralPill(_kindLabel(l, b.kind)),
                            NeutralPill(b.status.localized(l)),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l.adminBookingParties(
                            context.inSentence(personNameText(l, b.studentName)),
                            context.inSentence(personNameText(l, _names[b.landlordId] ?? '')),
                          ),
                          style: TextStyle(fontSize: 14, color: p.textBody),
                        ),
                        Text(l.adminBookingWhen(isoDateText(l, b.date), timeSlotLabel(l, b.timeSlot)), style: muted),
                        if (b.notes.isNotEmpty) Text(l.adminNoteShown(context.inSentence(b.notes)), style: muted),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: AppColors.rose600),
                    tooltip: l.commonDelete,
                    onPressed: _busy.contains(b.id) ? null : () => _delete(b),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
