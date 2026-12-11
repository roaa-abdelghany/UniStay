import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../shell/app_root.dart';
import '../shell/routes.dart';

/// Shown above the tabs while the signed-in account has not verified its email.
/// Writes (bookings, messages, reviews, saves, reports) are refused until it is verified.
class VerificationBanner extends StatefulWidget {
  const VerificationBanner({super.key});

  @override
  State<VerificationBanner> createState() => _VerificationBannerState();
}

class _VerificationBannerState extends State<VerificationBanner> {
  bool _busy = false;

  Future<void> _resend(String email) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final sent = await context.services.actions.resendVerificationEmail();
      if (sent && mounted) showToast(context, context.l10n.verifySentTo(email), ToastType.info);
    } on AppFailure catch (e) {
      if (mounted) showToast(context, failureText(context.l10n, e), ToastType.error);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.verifySendFailed, ToastType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _enterCode() async {
    await context.push(SharedRoutes.verifyEmail);
    // Hidden once the address is verified there.
    if (mounted) setState(() {});
  }

  Future<void> _checkVerified() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final verified = await context.services.auth.reloadEmailVerification();
      if (!mounted) return;
      if (verified) {
        final session = context.read<SessionCubit>();
        session.refreshPush();
        // Favorites saved before verification were not counted: count them now (best-effort).
        final me = session.state.profile;
        if (me != null) unawaited(context.services.actions.repairFavorites(me));
        showToast(context, context.l10n.verifyDone);
        // The banner rebuilds from the auth state, so the rebuild below hides it.
        setState(() {});
      } else {
        showToast(context, context.l10n.verifyNotYet, ToastType.info);
      }
    } catch (_) {
      if (mounted) showToast(context, context.l10n.verifyCheckFailed, ToastType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.services.auth;
    return BlocBuilder<SessionCubit, SessionState>(
      builder: (context, session) {
        final profile = session.profile;
        if (!session.isAuthenticated || profile == null || auth.isEmailVerified) {
          return const SizedBox.shrink();
        }
        final email = auth.currentEmail ?? profile.email;
        final hasCodes = context.services.emailCodes != null;
        final p = context.palette;
        return Material(
          color: context.isDark ? AppColors.amber900 : AppColors.amber50,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.verifyBanner(email),
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textPrimary),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    // With codes, the code screen also sends the link ("Send me a link instead").
                    if (hasCodes)
                      SmallButton(
                        label: context.l10n.emailCodeEnter,
                        onPressed: _busy ? null : _enterCode,
                        background: AppColors.primary,
                        foreground: Colors.white,
                      )
                    else
                      CooldownBuilder(
                        cooldown: context.services.verificationEmail,
                        uid: profile.id,
                        builder: (context, seconds) => SmallButton(
                          label: seconds == 0 ? context.l10n.verifyResend : context.l10n.verifyResendIn(seconds),
                          onPressed: _busy || seconds > 0 ? null : () => _resend(email),
                          background: seconds > 0 ? p.chip : AppColors.primary,
                          foreground: seconds > 0 ? p.textSecondary : Colors.white,
                        ),
                      ),
                    SmallButton(
                      label: context.l10n.verifyIHaveVerified,
                      onPressed: _busy ? null : _checkVerified,
                      background: p.chip,
                      foreground: p.textBody,
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
