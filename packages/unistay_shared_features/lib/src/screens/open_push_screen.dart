import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../shell/app_root.dart';
import '../shell/routes.dart';

/// Takes [router] to a tapped notification. Over a screen that is already there it is pushed, so
/// that the tabs underneath keep their state; before that (signed out, or still starting) it is
/// simply gone to, and the sign-in guard keeps it.
void openPush(GoRouter router, PushTarget target, {required bool signedIn}) {
  final here = router.routerDelegate.currentConfiguration;
  if (signedIn && here.isNotEmpty && here.uri.path != SharedRoutes.loading) {
    router.push(target.location);
  } else {
    router.go(target.location);
  }
}

/// The page of [PushTarget.path], for every app's router. It appears at once: it only passes through,
/// and a transition would keep the screens it replaced while the next ones are built.
Page<void> openPushPage(GoRouterState state, OpenPushScreen screen) =>
    NoTransitionPage<void>(key: state.pageKey, child: screen);

/// Shows [base] and, once it is there, [location] on top of it, so that going back leads to [base].
void goThenPush(GoRouter router, String base, String location, {Object? extra}) {
  router.go(base);
  WidgetsBinding.instance.addPostFrameCallback((_) => router.push(location, extra: extra));
}

/// The route of a tapped notification ([PushTarget.path]): looks up what the ids in its address
/// name, as the signed-in account may read it, and goes there. The routes it leads to are built
/// here and by the app, from those ids alone.
class OpenPushScreen extends StatefulWidget {
  const OpenPushScreen({
    super.key,
    required this.target,
    required this.home,
    required this.openBooking,
    this.listings,
    this.room,
  });

  /// Null when the address names nothing this app knows; [home] is then shown.
  final PushTarget? target;

  /// The app's first screen.
  final String home;

  /// Opens the app's bookings screen at [booking], or without one when it cannot be read.
  final void Function(GoRouter router, Booking? booking) openBooking;

  /// Where the owner's listings are; null in an app without them.
  final String? listings;

  /// Where the roommate home is; null in an app without it.
  final String? room;

  /// How long the server has to answer before the list is opened instead.
  static const lookupTimeout = Duration(seconds: 10);

  @override
  State<OpenPushScreen> createState() => _OpenPushScreenState();
}

class _OpenPushScreenState extends State<OpenPushScreen> {
  /// Counts the targets opened, so that a slow lookup for an earlier one does nothing.
  int _opening = 0;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(covariant OpenPushScreen old) {
    super.didUpdateWidget(old);
    // A second notification tapped while the first is still being looked up.
    if (widget.target != old.target) _schedule();
  }

  /// Navigating has to wait until this frame is built.
  void _schedule() {
    final opening = ++_opening;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && opening == _opening) unawaited(_open(opening));
    });
  }

  /// The first of [source] that [wanted] accepts; null when none arrives in time.
  Future<T?> _first<T>(Stream<T> source, bool Function(T value) wanted) async {
    final found = Completer<T?>();
    final subscription = source.listen(
      (value) {
        if (!found.isCompleted && wanted(value)) found.complete(value);
      },
      onError: (Object _) {
        if (!found.isCompleted) found.complete(null);
      },
      onDone: () {
        if (!found.isCompleted) found.complete(null);
      },
    );
    final timer = Timer(OpenPushScreen.lookupTimeout, () {
      if (!found.isCompleted) found.complete(null);
    });
    try {
      return await found.future;
    } finally {
      timer.cancel();
      unawaited(subscription.cancel());
    }
  }

  /// Whether the listing a conversation is about is gone. Unknown (it cannot be read in time) counts
  /// as still there: the rules decide each message.
  Future<bool> _listingRemoved(UniStayServices services, String propertyId) async {
    try {
      return await services.properties.getById(propertyId).timeout(OpenPushScreen.lookupTimeout) == null;
    } catch (_) {
      return false;
    }
  }

  Future<void> _open(int opening) async {
    final router = GoRouter.of(context);
    final target = widget.target;
    final me = context.read<SessionCubit>().state.profile;
    if (target == null || me == null) return router.go(widget.home);
    if (target.uid != me.id) {
      showToast(context, context.l10n.pushOtherAccount, ToastType.info);
      return router.go(widget.home);
    }
    final services = context.services;
    // Whether the user has not moved on, or tapped another notification, during the lookup.
    bool current() => mounted && opening == _opening && (ModalRoute.of(context)?.isCurrent ?? true);
    switch (target.kind) {
      case PushKind.message:
        final (propertyId, first, second) = ChatMessage.parseThreadId(target.id);
        final peer = first == me.id ? second : first;
        final removedLookup = _listingRemoved(services, propertyId);
        // The first answer may come from an empty cache, so an answer with a message is awaited.
        final messages = await _first<List<ChatMessage>>(
            services.chat.watchThread(me.id, target.id, limit: 1), (list) => list.isNotEmpty);
        if (!current()) return;
        // No message left: the conversation list shows what there is.
        if (messages == null) return router.go(SharedRoutes.messages);
        final last = messages.last;
        final listingRemoved = await removedLookup;
        if (!current()) return;
        goThenPush(
          router,
          SharedRoutes.messages,
          SharedRoutes.chat,
          extra: ChatArgs(
            threadId: target.id,
            propertyId: propertyId,
            propertyTitle: last.propertyTitle,
            peerId: peer,
            peerName: last.senderId == peer ? last.senderName : last.receiverName,
            listingRemoved: listingRemoved,
          ),
        );
      case PushKind.booking:
        final booking = await _first<Booking?>(services.bookings.watchById(target.id), (b) => b != null);
        if (!current()) return;
        final mine = booking != null && (booking.studentId == me.id || booking.landlordId == me.id);
        widget.openBooking(router, mine ? booking : null);
      case PushKind.verification:
        goThenPush(router, widget.home, SharedRoutes.verification);
      case PushKind.listings:
        final listings = widget.listings;
        if (listings != null) return router.go(listings);
        goThenPush(router, widget.home, SharedRoutes.notifications);
      case PushKind.room:
        final room = widget.room;
        if (room != null) return router.go(room);
        goThenPush(router, widget.home, SharedRoutes.notifications);
      case PushKind.inbox:
        goThenPush(router, widget.home, SharedRoutes.notifications);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: context.palette.background,
        body: const Center(child: CircularProgressIndicator()),
      );
}
