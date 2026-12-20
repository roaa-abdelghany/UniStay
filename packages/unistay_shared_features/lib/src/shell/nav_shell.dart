import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../screens/open_push_screen.dart';
import '../state/verification_cubit.dart';
import '../widgets/approval_banner.dart';
import '../widgets/verification_banner.dart';
import 'app_root.dart';

class NavItem {
  const NavItem(
      {required this.icon, required this.label, this.badge, this.change});
  final IconData icon;

  /// Another icon and label for as long as it gives them, for a tab whose page changes.
  final ({IconData icon, String label})? Function(BuildContext context)? change;

  /// The label shown under the icon, picked from the current translations.
  final String Function(AppLocalizations l) label;

  /// Optional unread count (e.g. messages).
  final int Function(BuildContext context)? badge;
}

/// The frame of the tabs: a bottom navigation bar, or on a wide window a rail at the side.
class NavShell extends StatelessWidget {
  const NavShell(
      {super.key, required this.navigationShell, required this.items});

  final StatefulNavigationShell navigationShell;
  final List<NavItem> items;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final needsApproval =
        context.watch<VerificationCubit?>()?.state.blocked ?? false;
    final wide = MediaQuery.sizeOf(context).width >= AppLayout.wideBreakpoint;
    final buttons = [
      for (var i = 0; i < items.length; i++)
        _NavButton(
          item: items[i],
          active: navigationShell.currentIndex == i,
          onTap: () => navigationShell.goBranch(i,
              initialLocation: i == navigationShell.currentIndex),
        ),
    ];
    final page = Column(
      children: [
        const VerificationBanner(),
        // Under the email banner while that shows; otherwise it is the first thing on screen.
        ApprovalBanner(
            atTop: needsApproval && context.services.auth.isEmailVerified),
        Expanded(
          // A boundary of its own, so that the tab's pages do not hide the banners from screen
          // readers.
          child: Semantics(
            container: true,
            child: Builder(
              // The banner already keeps clear of the status bar.
              builder: (body) => MediaQuery.removePadding(
                context: body,
                removeTop: needsApproval,
                child: _ForegroundPushToasts(
                  child: _TabFade(
                      index: navigationShell.currentIndex,
                      child: navigationShell),
                ),
              ),
            ),
          ),
        ),
      ],
    );
    // The back gesture or button: inside a tab it goes back a page; on another tab it goes to the first tab (Home)
    // instead of closing the app. Only Home lets the app close.
    return PopScope(
      canPop: navigationShell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        final router = GoRouter.of(context);
        if (router.canPop()) {
          router.pop();
        } else {
          navigationShell.goBranch(0);
        }
      },
      child: Scaffold(
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (wide) _SideRail(children: buttons),
            // Keyed, so the tabs keep their state when the window is resized.
            Expanded(
              key: const ValueKey('tabs'),
              // A boundary of its own: the tab's pages would otherwise hide the rail, painted before
              // them, from screen readers.
              child: Semantics(
                container: true,
                child: Builder(
                  builder: (body) {
                    if (!wide) return page;
                    // The rail keeps clear of the screen's start edge, so the tabs need not.
                    final rtl = Directionality.of(body) == TextDirection.rtl;
                    return MediaQuery.removePadding(
                        context: body,
                        removeLeft: !rtl,
                        removeRight: rtl,
                        child: page);
                  },
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: wide
            ? null
            : Container(
                decoration: BoxDecoration(
                  color: p.surface,
                  border: Border(top: BorderSide(color: p.border)),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Row(children: [
                      for (final button in buttons) Expanded(child: button)
                    ]),
                  ),
                ),
              ),
      ),
    );
  }
}

/// The tabs down the start edge of a wide window.
class _SideRail extends StatelessWidget {
  const _SideRail({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      key: const ValueKey('side-rail'),
      width: 104,
      decoration: BoxDecoration(
        color: p.surface,
        border: BorderDirectional(end: BorderSide(color: p.border)),
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final child in children)
                Padding(
                    padding: const EdgeInsets.only(bottom: 8), child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fades a tab in when it is chosen. [child] stays the same widget, so every tab keeps its state.
class _TabFade extends StatefulWidget {
  const _TabFade({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<_TabFade> createState() => _TabFadeState();
}

class _TabFadeState extends State<_TabFade>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 200), value: 1);
  late final _opacity =
      CurvedAnimation(parent: _controller, curve: Curves.easeOut);

  @override
  void didUpdateWidget(covariant _TabFade old) {
    super.didUpdateWidget(old);
    if (widget.index == old.index) return;
    if (reduceMotionOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _opacity.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _opacity, child: widget.child);
}

/// Shows push messages that arrive while the app is open as a toast.
class _ForegroundPushToasts extends StatefulWidget {
  const _ForegroundPushToasts({required this.child});

  final Widget child;

  @override
  State<_ForegroundPushToasts> createState() => _ForegroundPushToastsState();
}

class _ForegroundPushToastsState extends State<_ForegroundPushToasts> {
  StreamSubscription<({String title, String body, PushTarget? target})>? _sub;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_sub != null) return;
    _sub = context.services.push.foreground.listen((m) {
      if (!mounted) return;
      final message = [m.title, m.body].where((t) => t.isNotEmpty).join(': ');
      if (message.isEmpty) return;
      final target = m.target;
      // Taken now: the toast may be tapped after the shell has been covered or left.
      final router = target == null ? null : GoRouter.of(context);
      showToast(
          context,
          message,
          ToastType.info,
          target == null
              ? null
              : () => openPush(router!, target, signedIn: true));
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _NavButton extends StatelessWidget {
  const _NavButton(
      {required this.item, required this.active, required this.onTap});
  final NavItem item;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = active ? p.primaryText : p.textSecondary;
    final badge = item.badge?.call(context) ?? 0;
    final changed = item.change?.call(context);
    return Semantics(
      container: true,
      button: true,
      selected: active,
      child: InkResponse(
        onTap: onTap,
        radius: 32,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 52),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(changed?.icon ?? item.icon,
                      size: 22, color: color, weight: active ? 700 : 400),
                  if (badge > 0)
                    PositionedDirectional(
                        top: -8, end: -12, child: CountBadge(count: badge)),
                ],
              ),
              const SizedBox(height: 4),
              // As in Material's navigation bar, the label grows only a little with large text.
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.3,
                child: Text(
                  changed?.label ?? item.label(context.l10n),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600, color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
