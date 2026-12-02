import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../screens/open_push_screen.dart';
import '../state/chat_outbox_cubit.dart';
import '../state/user_list_cubit.dart';
import '../state/verification_cubit.dart';
import 'routes.dart';

/// Root widget shared by the apps: creates the session, settings, messages
/// and notifications cubits, plus any app-specific [extraProviders], then
/// builds a themed, localized `MaterialApp.router`.
///
/// A single-role app passes [role] and [routerBuilder]. The combined app uses
/// [UniStayAppRoot.multiRole]: it accepts both roles and shows the router of
/// the signed-in account's role.
class UniStayAppRoot extends StatefulWidget {
  const UniStayAppRoot({
    super.key,
    required this.services,
    required UserRole this.role,
    required this.title,
    required GoRouter Function(SessionCubit session) this.routerBuilder,
    this.extraProviders,
    this.splash,
  }) : roleRouters = null;

  const UniStayAppRoot.multiRole({
    super.key,
    required this.services,
    required this.title,
    required Map<UserRole, GoRouter Function(SessionCubit session)> this.roleRouters,
    this.extraProviders,
    this.splash,
  })  : role = null,
        routerBuilder = null;

  /// The animated start ([LaunchSplash]) in this brand's colours; null for none. A start that asks for
  /// a particular page (see [SharedRoutes.isLinkStart]) has none either.
  final SplashBrand? splash;

  final UniStayServices services;
  final UserRole? role;
  final String title;

  /// Builds the router once the session cubit exists (for redirects).
  final GoRouter Function(SessionCubit session)? routerBuilder;

  /// One router builder per role, for the combined app.
  final Map<UserRole, GoRouter Function(SessionCubit session)>? roleRouters;

  /// App-specific cubits, created with access to the session.
  final List<BlocProvider> Function(SessionCubit session, UniStayServices services)? extraProviders;

  @override
  State<UniStayAppRoot> createState() => _UniStayAppRootState();
}

class _UniStayAppRootState extends State<UniStayAppRoot> {
  late final SessionCubit _session = SessionCubit(
    auth: widget.services.auth,
    users: widget.services.users,
    requiredRole: widget.role,
    push: widget.services.push,
    local: widget.services.local,
  );
  late final SettingsCubit _settings = SettingsCubit();
  GoRouter? _router;
  StreamSubscription<SessionState>? _sessionSub;
  StreamSubscription<SettingsState>? _settingsSub;

  /// Ends the launch animation early.
  final LaunchSplashController _launch = LaunchSplashController();

  /// The splash of this start, decided once; null when it has none.
  SplashBrand? _splash;

  @override
  void initState() {
    super.initState();
    final start = WidgetsBinding.instance.platformDispatcher.defaultRouteName;
    if (!SharedRoutes.isLinkStart(start)) _splash = widget.splash;
    // Keeps the device's language and the profile's language in step (see [_syncLanguage]).
    _sessionSub = _session.stream.listen((_) {
      _syncLanguage();
      _repairFavorites();
    });
    _settingsSub = _settings.stream.listen((_) => _syncLanguage());
    _openedSub = widget.services.push.opened.listen(_openPush, onError: (Object _) {});
  }

  StreamSubscription<PushTarget>? _openedSub;

  /// A tapped notification: the current router goes to its route, which is built from the ids it
  /// carries. While signed out, the route is kept through sign-in like any other link.
  void _openPush(PushTarget target) {
    // The tap is not kept waiting for the launch animation.
    _launch.hurry();
    openPush(_routerFor(_session.state), target, signedIn: _session.state.isAuthenticated);
  }

  /// The signed-in account whose favorites were checked this session (once per verified start).
  String? _favoritesChecked;

  /// A verified session start re-counts favorites saved before the email was verified.
  void _repairFavorites() {
    final me = _session.state.profile;
    if (me == null || !widget.services.auth.isEmailVerified || _favoritesChecked == me.id) return;
    _favoritesChecked = me.id;
    unawaited(widget.services.actions.repairFavorites(me));
  }

  /// A language the user picked on this device is saved to the profile (best-effort, no-op when equal);
  /// without one, the device takes the profile's language. Waits until the saved preferences are read:
  /// before that, the default (English) would overwrite the profile.
  void _syncLanguage() {
    final me = _session.state.profile;
    if (me == null || !_settings.state.loaded) return;
    if (_settings.state.languageChosen) {
      unawaited(widget.services.actions.syncLanguage(me, _settings.state.language.name));
    } else {
      unawaited(_settings.adoptLanguage(me.language == 'ar' ? AppLanguage.ar : AppLanguage.en));
    }
  }

  /// The role the current [_router] was built for; null while signed out.
  UserRole? _routerKey;

  /// Keeps one router at a time, keyed by the signed-in role (null when signed out). Signed-out users get the
  /// first role's router (its welcome and auth screens offer both roles). A role change builds a fresh router,
  /// so no screen state from the previous session (such as a stale sign-up page) survives a sign-out.
  GoRouter _routerFor(SessionState s) {
    final builders = widget.roleRouters;
    if (builders == null) return _router ??= widget.routerBuilder!(_session);
    final key = s.profile?.role;
    if (_router == null || key != _routerKey) {
      final stale = _router;
      // A link opened while signed out is held by the old router; the new one has to be told. One that
      // arrived in the same moment as the sign-in has not been redirected yet, and is still its location.
      final held = _routerKey == null && key != null ? stale?.routeInformationProvider.value.uri : null;
      final from = held == null ? null : SharedRoutes.pendingLocation(held);
      _routerKey = key;
      _router = builders[key ?? builders.keys.first]!(_session);
      if (from != null || s.emailStep) {
        // The loading route's guard opens the email step for a new account, and otherwise the link
        // when this role serves it, and home when it does not.
        _router!.go(Uri(
          path: SharedRoutes.loading,
          queryParameters: from == null ? null : {SharedRoutes.returnParam: from},
        ).toString());
      }
      // The MaterialApp still points at the old router until this frame is built, so dispose it after the frame.
      if (stale != null) WidgetsBinding.instance.addPostFrameCallback((_) => stale.dispose());
    }
    return _router!;
  }

  @override
  void dispose() {
    _sessionSub?.cancel();
    _settingsSub?.cancel();
    _openedSub?.cancel();
    _router?.dispose();
    _session.close();
    _settings.close();
    _launch.dispose();
    super.dispose();
  }

  /// The app's screens, under the launch animation until they are ready to be seen: the account is known
  /// to be signed in or out, and the saved language and theme are read.
  Widget _launching(Widget app) {
    final brand = _splash;
    if (brand == null) return app;
    return Builder(
      builder: (context) {
        final signedKnown = context.select<SessionCubit, bool>((c) => c.state.status != SessionStatus.unknown);
        final settingsRead = context.select<SettingsCubit, bool>((c) => c.state.loaded);
        return LaunchSplash(
          brand: brand,
          title: widget.title,
          tagline: context.l10n.welcomeTagline,
          ready: signedKnown && settingsRead,
          controller: _launch,
          child: app,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.services;
    return RepositoryProvider.value(
      value: s,
      child: MultiBlocProvider(
        providers: [
          BlocProvider.value(value: _session),
          BlocProvider.value(value: _settings),
          BlocProvider(create: (_) => ConversationsCubit(session: _session, chat: s.chat)),
          BlocProvider(create: (_) => UnreadMessagesCubit(session: _session, chat: s.chat)),
          BlocProvider(create: (_) => BlockedCubit(session: _session, chat: s.chat)),
          BlocProvider(create: (_) => ChatOutboxCubit(session: _session, actions: s.actions)),
          BlocProvider(create: (_) => NotificationsCubit(session: _session, notifications: s.notifications)),
          BlocProvider(create: (_) => VerificationCubit(session: _session, verifications: s.verifications)),
          ...?widget.extraProviders?.call(_session, s),
        ],
        child: BlocBuilder<SessionCubit, SessionState>(
          // Only the combined app swaps routers: when the role changes, including signed-in <-> signed-out.
          buildWhen: (a, b) =>
              widget.roleRouters != null &&
              (a.isAuthenticated != b.isAuthenticated || a.profile?.role != b.profile?.role),
          builder: (context, session) => BlocBuilder<SettingsCubit, SettingsState>(
          builder: (context, settings) => MaterialApp.router(
            title: widget.title,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: settings.themeMode,
            locale: settings.locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            routerConfig: _routerFor(session),
            builder: (context, child) => _launching(AppFrame(child: child ?? const SizedBox.shrink())),
          ),
          ),
        ),
      ),
    );
  }
}

/// Caps the width of the app: a phone's width on a narrow window, and a wider column (with the tabs
/// in a rail at its side) from [AppLayout.wideBreakpoint]. The screens inside are told the width
/// they have, not the window's.
class AppFrame extends StatelessWidget {
  const AppFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final cap = media.size.width >= AppLayout.wideBreakpoint ? AppLayout.maxContentWidth : AppLayout.phoneWidth;
    final width = media.size.width < cap ? media.size.width : cap;
    return ColoredBox(
      color: context.isDark ? Colors.black : AppColors.slate200,
      child: Center(
        child: SizedBox(
          width: width,
          child: MediaQuery(data: media.copyWith(size: Size(width, media.size.height)), child: child),
        ),
      ),
    );
  }
}

/// Convenience accessors.
extension SessionX on BuildContext {
  UniStayServices get services => read<UniStayServices>();

  /// The signed-in profile (screens behind the auth guard only).
  UserProfile get me => read<SessionCubit>().state.profile!;
}
