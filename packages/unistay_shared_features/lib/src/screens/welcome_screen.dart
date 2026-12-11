import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';

import '../shell/routes.dart';

/// Splash / welcome screen with the campus illustration.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsCubit>().state;
    final dark = context.isDark;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dark
                ? const [AppColors.slate950, AppColors.slate950, AppColors.slate900]
                : const [Colors.white, Color(0xFFF9FBFF), Color(0xFFF3F8FF)],
          ),
        ),
        child: SafeArea(
          // Fills the window, and scrolls where large text does not fit it.
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
              child: Column(
                children: [
                  const SizedBox(height: 16),
                  // The launch animation comes to rest on these two.
                  const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SplashAnchor(slot: SplashSlot.logo, child: UniStayLogo(size: LogoSize.lg)),
                  ),
                  const SizedBox(height: 12),
                  SplashAnchor(
                    slot: SplashSlot.tagline,
                    child: Text(
                      context.l10n.welcomeTagline,
                      textAlign: TextAlign.center,
                      style: LaunchSplash.taglineStyle(context.palette.primaryText),
                    ),
                  ),
                  SizedBox(
                    height: (box.maxHeight * 0.4).clamp(160, 360).toDouble(),
                    child: Center(
                      // Bleed slightly past the side padding like the prototype.
                      child: Transform.scale(scale: 1.12, child: const CampusIllustration()),
                    ),
                  ),
                  PrimaryButton(
                      label: context.l10n.welcomeGetStarted,
                      onPressed: () => context.push(_carry(context, SharedRoutes.signup))),
                  const SizedBox(height: 12),
                  OutlineBrandButton(
                      label: context.l10n.welcomeHaveAccount,
                      onPressed: () => context.push(_carry(context, SharedRoutes.login))),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    children: [
                      _MiniToggle(
                        icon: Icons.language_rounded,
                        label:
                            settings.isArabic ? context.l10n.languageToggleEnglish : context.l10n.languageToggleArabic,
                        onTap: () => context.read<SettingsCubit>().toggleLanguage(),
                      ),
                      _MiniToggle(
                        icon: settings.darkMode ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                        label: settings.darkMode ? context.l10n.themeToggleLight : context.l10n.themeToggleDark,
                        onTap: () => context.read<SettingsCubit>().toggleDarkMode(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniToggle extends StatelessWidget {
  const _MiniToggle({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton.icon(
        onPressed: onTap,
        style: TextButton.styleFrom(foregroundColor: context.palette.textSecondary),
        icon: Icon(icon, size: 16),
        label: Text(label, style: const TextStyle(fontSize: 14)),
      );
}

/// Shown while Firebase restores the session.
class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: context.palette.surface,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const UniStayLogo(),
              const SizedBox(height: 16),
              Text(
                context.l10n.shellLoading,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.palette.textSecondary),
              ),
            ],
          ),
        ),
      );
}

/// The auth-screen path for [path], keeping the location the visitor asked for (see [SharedRoutes.redirect]).
String _carry(BuildContext context, String path) => SharedRoutes.carryReturn(path, GoRouterState.of(context).uri);
