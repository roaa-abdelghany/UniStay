import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import 'screens/activity.dart';
import 'screens/billing.dart';
import 'screens/bookings.dart';
import 'screens/listings.dart';
import 'screens/login.dart';
import 'screens/overview.dart';
import 'screens/reports.dart';
import 'screens/reviews.dart';
import 'screens/support.dart';
import 'screens/users.dart';
import 'screens/verifications.dart';
import 'sections.dart';

class AdminApp extends StatefulWidget {
  const AdminApp(
      {super.key,
      required this.services,
      this.splash = false,
      this.initialSection = AdminSection.overview});

  final UniStayServices services;
  @visibleForTesting
  final AdminSection initialSection;

  /// Whether the app starts with the animation ([LaunchSplash]).
  final bool splash;

  @override
  State<AdminApp> createState() => _AdminAppState();
}

class _AdminAppState extends State<AdminApp> {
  /// Whether the first screen is decided: sign in, a refusal, or the dashboard.
  bool _ready = false;

  void _onReady() {
    if (!_ready && mounted) setState(() => _ready = true);
  }

  @override
  Widget build(BuildContext context) => BlocProvider(
        create: (_) => SettingsCubit(),
        child: BlocBuilder<SettingsCubit, SettingsState>(
          builder: (context, settings) => MaterialApp(
            title: 'UniStay Admin',
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: settings.themeMode,
            locale: settings.locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            builder: !widget.splash
                ? null
                : (context, child) => LaunchSplash(
                      brand: SplashBrand.admin,
                      title: 'UniStay Admin',
                      tagline: context.l10n.adminSplashTagline,
                      ready: _ready && settings.loaded,
                      child: child!,
                    ),
            home: AdminGate(
              services: widget.services,
              onReady: _onReady,
              initialSection: widget.initialSection,
            ),
          ),
        ),
      );
}

/// Shows the login screen when signed out, a refusal for non-admins, and the dashboard for admins.
class AdminGate extends StatefulWidget {
  const AdminGate(
      {super.key,
      required this.services,
      this.onReady,
      this.initialSection = AdminSection.overview});

  final UniStayServices services;

  /// Told once the first screen to show is known.
  final VoidCallback? onReady;
  @visibleForTesting
  final AdminSection initialSection;

  @override
  State<AdminGate> createState() => _AdminGateState();
}

class _AdminGateState extends State<AdminGate> {
  late final Stream<String?> _authStream =
      widget.services.auth.authStateChanges();

  @override
  Widget build(BuildContext context) => StreamBuilder<String?>(
        stream: _authStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _Shown(widget.onReady,
                child: _Message(title: context.l10n.adminSignInCheckFailed));
          }
          // hasData is false for a signed-out null, so wait on the connection state instead.
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(
                body: Center(child: CircularProgressIndicator()));
          }
          final uid = snapshot.data;
          if (uid == null) {
            return _Shown(widget.onReady,
                child: LoginScreen(services: widget.services));
          }
          return _AdminCheck(
            key: ValueKey(uid),
            services: widget.services,
            uid: uid,
            onReady: widget.onReady,
            initialSection: widget.initialSection,
          );
        },
      );
}

/// Calls [onShown] after [child] has first been built.
class _Shown extends StatefulWidget {
  const _Shown(this.onShown, {required this.child});

  final VoidCallback? onShown;
  final Widget child;

  @override
  State<_Shown> createState() => _ShownState();
}

class _ShownState extends State<_Shown> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.onShown?.call());
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Checks the account once per signed-in user: it must verify its email first, then be on the admin list.
class _AdminCheck extends StatefulWidget {
  const _AdminCheck({
    super.key,
    required this.services,
    required this.uid,
    this.onReady,
    this.initialSection = AdminSection.overview,
  });

  final UniStayServices services;
  final String uid;
  final VoidCallback? onReady;
  @visibleForTesting
  final AdminSection initialSection;

  @override
  State<_AdminCheck> createState() => _AdminCheckState();
}

class _AdminCheckState extends State<_AdminCheck> {
  late bool _verified = widget.services.auth.isEmailVerified;
  bool _busy = false;

  /// Only asked once the email is verified: the rules refuse the admin lookup for unverified accounts.
  Future<bool>? _isAdmin;

  @override
  void initState() {
    super.initState();
    if (_verified) _isAdmin = widget.services.admin.isAdmin(widget.uid);
  }

  // A block: the callback of setState must not return the future it assigns.
  void _retry() => setState(() {
        _isAdmin = widget.services.admin.isAdmin(widget.uid);
      });

  Future<void> _sendVerification() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final sent = await widget.services.actions.resendVerificationEmail();
      if (sent && mounted) {
        showToast(context, context.l10n.adminVerificationSent, ToastType.info);
      }
    } on AppFailure catch (e) {
      if (mounted) {
        showToast(context, failureText(context.l10n, e), ToastType.error);
      }
    } catch (_) {
      if (mounted) {
        showToast(context, context.l10n.verifySendFailed, ToastType.error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkVerified() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final verified = await widget.services.auth.reloadEmailVerification();
      if (!mounted) return;
      if (verified) {
        setState(() {
          _verified = true;
          _isAdmin = widget.services.admin.isAdmin(widget.uid);
        });
      } else {
        showToast(context, context.l10n.verifyNotYet, ToastType.info);
      }
    } catch (_) {
      if (mounted) {
        showToast(context, context.l10n.verifyCheckFailed, ToastType.error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_verified) {
      return _Shown(
        widget.onReady,
        child: _VerifyGate(
          email: widget.services.auth.currentEmail ?? '',
          busy: _busy,
          onSend: _sendVerification,
          cooldown: widget.services.verificationEmail,
          uid: widget.uid,
          onChecked: _checkVerified,
          onSignOut: () => widget.services.auth.signOut(),
        ),
      );
    }
    return FutureBuilder<bool>(
      future: _isAdmin,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
              body: Center(child: CircularProgressIndicator()));
        }
        return _Shown(widget.onReady, child: _checked(context, snapshot));
      },
    );
  }

  /// The screen for the answer about this account.
  Widget _checked(BuildContext context, AsyncSnapshot<bool> snapshot) {
    if (snapshot.hasError) {
      return _Message(
        title: context.l10n.adminAccessCheckFailed,
        actionLabel: context.l10n.commonRetry,
        onAction: _retry,
        secondaryLabel: context.l10n.commonSignOut,
        onSecondary: () => widget.services.auth.signOut(),
      );
    }
    if (snapshot.data != true) {
      return _Message(
        title: context.l10n.adminNotAdministrator,
        actionLabel: context.l10n.commonSignOut,
        onAction: () => widget.services.auth.signOut(),
      );
    }
    return AdminShell(
      services: widget.services,
      adminId: widget.uid,
      initialSection: widget.initialSection,
    );
  }
}

/// Shown until the admin account has verified its email address.
class _VerifyGate extends StatelessWidget {
  const _VerifyGate({
    required this.email,
    required this.busy,
    required this.onSend,
    required this.cooldown,
    required this.uid,
    required this.onChecked,
    required this.onSignOut,
  });

  /// The wait between two verification emails to [uid].
  final ResendCooldown cooldown;
  final String uid;

  final String email;
  final bool busy;
  final VoidCallback onSend;
  final VoidCallback onChecked;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    context.l10n.adminVerifyTitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 16),
                  ),
                  if (email.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(email, textAlign: TextAlign.center),
                  ],
                  const SizedBox(height: 20),
                  CooldownBuilder(
                    cooldown: cooldown,
                    uid: uid,
                    builder: (context, seconds) => PrimaryButton(
                      label: seconds == 0
                          ? context.l10n.adminSendVerification
                          : context.l10n.verifyResendIn(seconds),
                      loading: busy,
                      onPressed: busy || seconds > 0 ? null : onSend,
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlineBrandButton(
                    label: context.l10n.verifyIHaveVerified,
                    onPressed: busy ? null : onChecked,
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                      onPressed: busy ? null : onSignOut,
                      child: Text(context.l10n.commonSignOut)),
                ],
              ),
            ),
          ),
        ),
      );
}

class _Message extends StatelessWidget {
  const _Message({
    required this.title,
    this.actionLabel,
    this.onAction,
    this.secondaryLabel,
    this.onSecondary,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 16)),
                const SizedBox(height: 16),
                if (actionLabel != null)
                  PrimaryButton(
                      label: actionLabel!, expand: false, onPressed: onAction),
                if (secondaryLabel != null)
                  TextButton(
                      onPressed: onSecondary, child: Text(secondaryLabel!)),
              ],
            ),
          ),
        ),
      );
}

/// Dashboard frame: a sidebar on wide screens, a drawer on narrow ones.
class AdminShell extends StatefulWidget {
  const AdminShell({
    super.key,
    required this.services,
    required this.adminId,
    this.initialSection = AdminSection.overview,
  });

  final UniStayServices services;
  final String adminId;
  @visibleForTesting
  final AdminSection initialSection;

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  late AdminSection _section = widget.initialSection;

  Future<void> _signOut() async {
    try {
      await widget.services.auth.signOut();
    } catch (_) {
      if (mounted) {
        showToast(context, context.l10n.adminSignOutFailed, ToastType.error);
      }
    }
  }

  void _open(AdminSection section) => setState(() => _section = section);

  Widget get _page {
    final services = widget.services;
    final adminId = widget.adminId;
    return switch (_section) {
      AdminSection.overview =>
        OverviewScreen(services: services, onOpen: _open),
      AdminSection.verifications =>
        VerificationsScreen(services: services, adminId: adminId),
      AdminSection.users => UsersScreen(services: services, adminId: adminId),
      AdminSection.listings =>
        ListingsScreen(services: services, adminId: adminId),
      AdminSection.bookings =>
        BookingsScreen(services: services, adminId: adminId),
      AdminSection.reviews =>
        ReviewsScreen(services: services, adminId: adminId),
      AdminSection.reports =>
        ReportsScreen(services: services, adminId: adminId),
      AdminSection.support =>
        SupportScreen(services: services, adminId: adminId),
      AdminSection.billing =>
        BillingScreen(services: services, adminId: adminId),
      AdminSection.activity => ActivityScreen(services: services),
    };
  }

  /// The chosen section, fading in over a plain background. With reduced motion it is simply there.
  Widget get _fadedPage => TweenAnimationBuilder<double>(
        key: ValueKey(_section),
        tween: Tween(begin: 0, end: 1),
        duration: motionDuration(context, const Duration(milliseconds: 200)),
        curve: Curves.easeOut,
        builder: (_, opacity, child) => Opacity(opacity: opacity, child: child),
        child: _page,
      );

  String _title(AppLocalizations l, AdminSection section) => switch (section) {
        AdminSection.overview => l.adminNavOverview,
        AdminSection.verifications => l.adminNavVerifications,
        AdminSection.users => l.adminNavUsers,
        AdminSection.listings => l.adminNavListings,
        AdminSection.bookings => l.adminNavBookings,
        AdminSection.reviews => l.adminNavReviews,
        AdminSection.reports => l.adminNavReports,
        AdminSection.support => l.adminNavSupport,
        AdminSection.billing => l.adminNavBilling,
        AdminSection.activity => l.adminNavActivity,
      };

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 720;
    final l = context.l10n;
    final p = context.palette;
    final settings = context.watch<SettingsCubit>().state;

    Widget menu({required bool inDrawer}) => SingleChildScrollView(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final section in AdminSection.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: ListTile(
                    enabled: AdminSection.available.contains(section),
                    selected: section == _section,
                    selectedTileColor: p.primarySoft,
                    selectedColor: p.primaryText,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    leading: Icon(section.icon, size: 20),
                    title: Text(_title(l, section)),
                    subtitle: AdminSection.available.contains(section)
                        ? null
                        : Text(l.adminComingSoon),
                    onTap: AdminSection.available.contains(section)
                        ? () {
                            if (inDrawer) Navigator.of(context).pop();
                            _open(section);
                          }
                        : null,
                  ),
                ),
            ],
          ),
        );

    return Scaffold(
      appBar: AppBar(
        title: Text(_title(l, _section)),
        actions: [
          IconButton(
            icon: Icon(settings.darkMode
                ? Icons.light_mode_outlined
                : Icons.dark_mode_outlined),
            tooltip: l.adminToggleTheme,
            onPressed: () => context.read<SettingsCubit>().toggleDarkMode(),
          ),
          TextButton(
            onPressed: () => context.read<SettingsCubit>().toggleLanguage(),
            child: Text(settings.isArabic
                ? l.languageToggleEnglish
                : l.languageToggleArabic),
          ),
          IconButton(
              icon: const Icon(Icons.logout),
              tooltip: l.commonSignOut,
              onPressed: _signOut),
        ],
      ),
      drawer:
          wide ? null : Drawer(child: SafeArea(child: menu(inDrawer: true))),
      body: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: width >= 1100 ? 240 : 200,
                  child:
                      Material(color: p.surface, child: menu(inDrawer: false)),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: _fadedPage),
              ],
            )
          : _fadedPage,
    );
  }
}
