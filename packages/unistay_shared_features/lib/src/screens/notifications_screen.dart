import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../notification_text.dart';
import '../shell/app_root.dart';
import '../state/user_list_cubit.dart';
import '../widgets/blocking.dart';

/// The inbox, by day. A card opens the bookings screen when it is about a booking; swiping it toward
/// the start edge, or "Clear all", removes it with a few seconds to undo (see [NotificationsCubit]).
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, required this.onOpenBookings, this.onOpenRoom});

  /// Opens the roommate home for a notice about its fridge or tasks; null in an app without it.
  final void Function(BuildContext context)? onOpenRoom;

  /// Opens the app's own bookings screen for a notification about a booking, on the card of that
  /// booking's kind (see [AppNotification.bookingKind]).
  final void Function(BuildContext context, AppNotification notification) onOpenBookings;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> with SingleTickerProviderStateMixin {
  /// Runs while cleared cards leave, one shortly after the other.
  late final AnimationController _exit =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 300));

  /// The cleared cards that are still on their way out, and whose they are.
  ({String uid, List<AppNotification> items})? _leaving;

  bool get _reduceMotion => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void dispose() {
    _exit.dispose();
    super.dispose();
  }

  Future<void> _markAllRead(String uid) async {
    try {
      await context.services.notifications.markAllRead(uid);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.notificationsMarkFailed, ToastType.error);
    }
  }

  Future<void> _markRead(String uid, String id) async {
    try {
      await context.services.notifications.markRead(uid, id);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.notificationsMarkFailed, ToastType.error);
    }
  }

  bool _opensRoom(AppNotification n) {
    final code = n.code ?? '';
    return widget.onOpenRoom != null && (code.startsWith('fridge_') || code.startsWith('chore_'));
  }

  void _open(String uid, AppNotification n) {
    if (!n.read) unawaited(_markRead(uid, n.id));
    if (n.bookingId?.isNotEmpty ?? false) widget.onOpenBookings(context, n);
    if (_opensRoom(n)) widget.onOpenRoom?.call(context);
  }

  void _delete(String id) {
    final removal = context.read<NotificationsCubit>().delete(id);
    if (removal != null) _offerUndo(context.l10n.notificationsDeleted, removal);
  }

  Future<void> _clearAll(String uid) async {
    final cubit = context.read<NotificationsCubit>();
    if (cubit.state.items.isEmpty) return;
    // Taken now: what arrives while the question is open was not part of it.
    final newest = cubit.state.items.map((n) => n.createdAt).reduce(max);
    final l = context.l10n;
    final confirmed = await showConfirmDialog(
      context,
      title: l.notificationsClearTitle,
      message: l.notificationsClearMessage,
      confirmLabel: l.notificationsClearAll,
      danger: true,
    );
    if (!confirmed || !mounted) return;
    final shown = cubit.state.items;
    final removal = cubit.clearAll(uid: uid, newest: newest);
    if (removal == null) return;
    _offerUndo(context.l10n.notificationsCleared, removal);
    if (_reduceMotion) return;
    setState(() => _leaving = (uid: uid, items: [for (final n in shown) if (n.createdAt <= newest) n]));
    await _exit.forward(from: 0);
    if (mounted) setState(() => _leaving = null);
  }

  /// The snack bar belongs to the app, so it stays when the screen is left. It closes with the
  /// removal's undo window.
  void _offerUndo(String message, NotificationRemoval removal) {
    final cubit = context.read<NotificationsCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    // Only the latest removal is offered; an earlier one still ends on its own time.
    messenger
      ..clearSnackBars()
      ..removeCurrentSnackBar();
    var open = true;
    final bar = messenger.showSnackBar(SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      duration: NotificationsCubit.undoWindow,
      // A snack bar with an action would otherwise stay until dismissed.
      persist: false,
      action: SnackBarAction(
        label: l.commonUndo,
        onPressed: () {
          // The action closes the bar itself.
          open = false;
          cubit.undo(removal);
        },
      ),
    ));
    unawaited(bar.closed.then((_) => open = false));
    unawaited(removal.closed.then((_) {
      if (open && messenger.mounted) bar.close();
    }));
    unawaited(removal.sent.then((ok) {
      if (!ok && messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(l.notificationsDeleteFailed)));
      }
    }));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final inbox = context.watch<NotificationsCubit>().state;
    final me = context.watch<SessionCubit>().state.profile;
    final language = context.watch<SettingsCubit>().state.language.name;
    if (me == null) return const SizedBox.shrink();

    // Cards on their way out are drawn after those that stay (they are the older ones).
    final kept = {for (final n in inbox.items) n.id};
    final leaving = [
      if (_leaving?.uid == me.id)
        for (final n in _leaving!.items)
          if (!kept.contains(n.id)) n,
    ];
    final items = [...inbox.items, ...leaving];

    final Widget body;
    if (items.isEmpty && inbox.error != null) {
      body = PageState(
        child: ErrorState(
          title: l.notificationsLoadFailed,
          retryLabel: l.commonRetry,
          onRetry: context.read<NotificationsCubit>().retry,
        ),
      );
    } else if (items.isEmpty) {
      body = inbox.loading ? LoadingState(label: l.commonLoadingDots) : const _EmptyInbox();
    } else {
      body = Column(
        children: [
          SizedBox(
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Wrap(
                alignment: WrapAlignment.end,
                children: [
                  _HeaderAction(label: l.notificationsMarkAllRead, onPressed: () => _markAllRead(me.id)),
                  _HeaderAction(
                    label: l.notificationsClearAll,
                    color: p.dangerText,
                    onPressed: inbox.items.isEmpty ? null : () => _clearAll(me.id),
                  ),
                ],
              ),
            ),
          ),
          if (inbox.error != null)
            LoadFailedRow(
                message: l.notificationsLoadFailed, onRetry: context.read<NotificationsCubit>().retry),
          Expanded(child: _list(me.id, items, [for (final n in leaving) n.id], language)),
        ],
      );
    }

    return Scaffold(
      backgroundColor: p.background,
      appBar: SubHeader(title: l.notificationsTitle),
      body: body,
    );
  }

  Widget _list(String uid, List<AppNotification> items, List<String> leaving, String language) {
    final l = context.l10n;
    final now = DateTime.now();
    final reduceMotion = _reduceMotion;
    final days = <String, List<AppNotification>>{};
    for (final n in items) {
      days.putIfAbsent(_dayLabel(l, n.createdAt, now), () => []).add(n);
    }

    Animation<double> exitOf(String id) {
      final place = leaving.indexOf(id);
      if (place < 0) return kAlwaysDismissedAnimation;
      // Cards below the first few leave together: they are mostly off screen.
      final start = min(place, 5) * 0.08;
      return _exit.drive(CurveTween(curve: Interval(start, start + 0.6, curve: Curves.easeIn)));
    }

    final rows = <Widget>[
      for (final day in days.entries) ...[
        _DayHeader(key: ValueKey('day-${day.key}'), label: day.key),
        for (final n in day.value)
          _Leaving(
            key: ValueKey('row-${n.id}'),
            progress: exitOf(n.id),
            child: Dismissible(
              key: ValueKey('swipe-${n.id}'),
              direction: DismissDirection.endToStart,
              movementDuration: reduceMotion ? Duration.zero : const Duration(milliseconds: 200),
              resizeDuration: reduceMotion ? null : const Duration(milliseconds: 200),
              background: const _DeleteBackground(),
              onDismissed: (_) => _delete(n.id),
              // The gap is inside, so it collapses with the card.
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Semantics(
                  container: true,
                  // The same removal for those who cannot swipe.
                  customSemanticsActions: {CustomSemanticsAction(label: l.commonDelete): () => _delete(n.id)},
                  child: _NotificationCard(
                    notification: n,
                    language: language,
                    onTap: n.read && (n.bookingId?.isEmpty ?? true) && !_opensRoom(n) ? null : () => _open(uid, n),
                  ),
                ),
              ),
            ),
          ),
      ],
    ];
    final places = {for (var i = 0; i < rows.length; i++) rows[i].key!: i};

    final more = context.read<NotificationsCubit>().state.hasMore;

    return IgnorePointer(
      ignoring: leaving.isNotEmpty,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        itemCount: rows.length + (more ? 1 : 0),
        itemBuilder: (_, i) => i < rows.length
            ? rows[i]
            : LoadMoreButton(onPressed: context.read<NotificationsCubit>().loadMore),
        // Keeps a card's swipe in progress when the rows above it change.
        findChildIndexCallback: (key) => places[key],
      ),
    );
  }
}

/// "Today", "Yesterday" or the date.
String _dayLabel(AppLocalizations l, int millis, DateTime now) =>
    millis <= 0 ? l.notificationsEarlier : dayText(l, millis, now: now);

IconData _iconFor(NotificationType type) => switch (type) {
      NotificationType.booking => Icons.event_note_rounded,
      NotificationType.visit => Icons.directions_walk_rounded,
      NotificationType.message => Icons.chat_bubble_outline_rounded,
      NotificationType.match => Icons.auto_awesome_rounded,
      NotificationType.price => Icons.sell_outlined,
      NotificationType.availability => Icons.home_work_outlined,
    };

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({required this.label, required this.onPressed, this.color});

  final String label;

  /// Null for the theme's own.
  final Color? color;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: color,
          textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        child: Text(label),
      );
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 8),
          child: Text(
            label,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: context.palette.textMuted),
          ),
        ),
      );
}

/// Fades a cleared card out toward the start edge as [progress] goes from 0 to 1.
class _Leaving extends StatelessWidget {
  const _Leaving({super.key, required this.progress, required this.child});

  final Animation<double> progress;
  final Widget child;

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: ReverseAnimation(progress),
        child: SlideTransition(
          position: progress.drive(Tween(begin: Offset.zero, end: const Offset(-0.4, 0))),
          // Mirrors the direction in right-to-left layouts.
          textDirection: Directionality.of(context),
          child: child,
        ),
      );
}

/// What shows behind a card being swiped away.
class _DeleteBackground extends StatelessWidget {
  const _DeleteBackground();

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsetsDirectional.only(end: 20),
        alignment: AlignmentDirectional.centerEnd,
        decoration: BoxDecoration(color: AppColors.rose600, borderRadius: BorderRadius.circular(16)),
        child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
      );
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({required this.notification, required this.language, required this.onTap});

  final AppNotification notification;
  final String language;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final n = notification;
    final copy = notificationText(n.code, n.args, language);
    // A stored title or body (no code to translate) reads in its own direction.
    Widget line(String? translated, String stored, TextStyle style) =>
        translated == null ? UserText(stored, style: style) : Text(translated, style: style);
    final unreadTint =
        context.isDark ? AppColors.blue950.withValues(alpha: 0.3) : AppColors.blue50.withValues(alpha: 0.7);
    return Material(
      color: n.read ? p.surface : Color.alphaBlend(unreadTint, p.background),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: n.read ? p.border : (context.isDark ? const Color(0xFF1E3A8A) : AppColors.blue200),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: p.primarySoft, borderRadius: BorderRadius.circular(12)),
                child: Icon(_iconFor(n.type), size: 18, color: p.primaryText),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: line(copy?.title, n.title,
                              TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                        ),
                        if (!n.read)
                          Container(
                            margin: const EdgeInsetsDirectional.only(top: 4, start: 8),
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    line(copy?.body, n.body, TextStyle(fontSize: 14, color: p.textBody)),
                    if (n.createdAt > 0) ...[
                      const SizedBox(height: 6),
                      // The day is in the header above.
                      Text(timeText(context.l10n, n.createdAt), style: TextStyle(fontSize: 12, color: p.textMuted)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The empty inbox, rising into place.
class _EmptyInbox extends StatelessWidget {
  const _EmptyInbox();

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: (MediaQuery.maybeDisableAnimationsOf(context) ?? false)
              ? Duration.zero
              : const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          builder: (_, v, child) => Opacity(
            opacity: v,
            child: Transform.translate(
              offset: Offset(0, (1 - v) * 16),
              child: Transform.scale(scale: 0.95 + 0.05 * v, child: child),
            ),
          ),
          child: EmptyState(icon: Icons.notifications_none_rounded, title: context.l10n.notificationsEmpty),
        ),
      );
}
