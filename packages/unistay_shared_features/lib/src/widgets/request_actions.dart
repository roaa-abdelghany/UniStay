import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../screens/tenancy_draft_screen.dart';
import '../shell/app_root.dart';

/// What either party of a request may do besides answering it: open a tenancy agreement draft (an
/// accepted move-in) and report the request.
class RequestActions extends StatelessWidget {
  const RequestActions({super.key, required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final me = context.watch<SessionCubit>().state.profile;
    if (me == null || (me.id != booking.studentId && me.id != booking.landlordId)) {
      return const SizedBox.shrink();
    }
    ButtonStyle style(Color color) => TextButton.styleFrom(
          foregroundColor: color,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        );
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (TenancyTerms.offeredFor(booking))
            TextButton.icon(
              onPressed: () => Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute<void>(builder: (_) => TenancyDraftScreen(booking: booking, me: me)),
              ),
              icon: const Icon(Icons.description_outlined, size: 16),
              label: Text(l.tenancyOpen),
              style: style(p.primaryText),
            )
          else
            const SizedBox.shrink(),
          TextButton.icon(
            onPressed: () => _report(context, me),
            icon: const Icon(Icons.flag_outlined, size: 16),
            label: Text(l.requestReport),
            style: style(p.textSecondary),
          ),
        ],
      ),
    );
  }

  /// Asks why the request is reported, then files the report.
  Future<void> _report(BuildContext context, UserProfile me) async {
    final l = context.l10n;
    final actions = context.services.actions;
    final reason = await showModalCard<String>(
      context,
      title: l.requestReportTitle,
      builder: (sheet) => Material(
        type: MaterialType.transparency,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final r in Catalog.bookingReportReasons)
              ListTile(
                title: Text(reportReasonLabel(sheet.l10n, r)),
                onTap: () => Navigator.of(sheet).pop(r),
              ),
          ],
        ),
      ),
    );
    if (reason == null || !context.mounted) return;
    try {
      await actions.reportBooking(me, booking, reason);
      if (context.mounted) showToast(context, l.requestReportSubmitted);
    } on AppFailure catch (e) {
      if (context.mounted) showToast(context, failureText(l, e), ToastType.error);
    } catch (_) {
      if (context.mounted) showToast(context, l.reportSubmitFailed, ToastType.error);
    }
  }
}
