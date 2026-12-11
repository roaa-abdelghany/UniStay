import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../shell/routes.dart';
import '../state/verification_cubit.dart';

/// What an account's verification status means, in a sentence.
String verificationStatusText(AppLocalizations l, VerificationStatus status) => switch (status) {
      VerificationStatus.none => l.verificationStatusNone,
      VerificationStatus.pending => l.verificationStatusPending,
      VerificationStatus.approved => l.verificationStatusApproved,
      VerificationStatus.resubmit => l.verificationStatusResubmit,
      VerificationStatus.rejected => l.verificationStatusRejected,
      VerificationStatus.revoked => l.verificationStatusRevoked,
      VerificationStatus.expired => l.verificationStatusExpired,
    };

/// What holds for [record] now, in a sentence. An approval past its end that is not marked yet says
/// that new documents have to wait.
String verificationRecordText(AppLocalizations l, Verification? record) {
  if (record == null) return l.verificationStatusNone;
  return record.hasLapsed(DateTime.now().millisecondsSinceEpoch)
      ? l.verificationStatusLapsed
      : verificationStatusText(l, record.status);
}

/// Shown while approval is required and the signed-in account has none: what it cannot do, where it
/// stands, and the way to the Verification screen. Takes no space otherwise, nor where no
/// [VerificationCubit] is provided.
class ApprovalBanner extends StatelessWidget {
  const ApprovalBanner({super.key, this.atTop = false});

  /// Keeps the text clear of the status bar when nothing is above the banner.
  final bool atTop;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<VerificationCubit?>()?.state;
    final me = context.watch<SessionCubit>().state.profile;
    if (state == null || me == null || !state.blocked) return const SizedBox.shrink();
    final l = context.l10n;
    final p = context.palette;
    return Material(
      color: context.isDark ? AppColors.amber900 : AppColors.amber50,
      child: SafeArea(
        top: atTop,
        bottom: false,
        child: SizedBox(
          width: double.infinity,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  me.isLandlord ? l.verificationBannerLandlord : l.verificationBannerStudent,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary),
                ),
                const SizedBox(height: 2),
                Text(verificationRecordText(l, state.record), style: TextStyle(fontSize: 14, color: p.textBody)),
                const SizedBox(height: 6),
                SmallButton(
                  label: l.verificationBannerOpen,
                  onPressed: () => context.push(SharedRoutes.verification),
                  background: AppColors.primary,
                  foreground: Colors.white,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
