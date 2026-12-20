import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

/// Says on one of the owner's listings that students are not shown it, and why: the account's
/// suspension, a withdrawn or expired approval, or both. Takes no space on a listing that is not
/// hidden.
class HiddenListingMark extends StatelessWidget {
  const HiddenListingMark({super.key, required this.listing, this.padding = EdgeInsetsDirectional.zero});

  final Property listing;

  /// Around the mark, only when there is one.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    if (listing.paused) {
      final ar = context.l10n.localeName.startsWith('ar');
      return Padding(
        padding: padding,
        child: Pill(
          label: ar ? 'متوقف: تجاوز باقتك. لم يُحذف' : 'Paused: over your plan. Nothing is deleted',
          background: Colors.orange.shade100,
          foreground: Colors.orange.shade900,
          icon: Icons.pause_circle_outline,
          fontSize: 12,
        ),
      );
    }
    return listing.hidden
        ? Padding(padding: padding, child: _Mark(key: ValueKey(listing.landlordId), ownerId: listing.landlordId))
        : const SizedBox.shrink();
  }
}

class _Mark extends StatefulWidget {
  const _Mark({super.key, required this.ownerId});

  final String ownerId;

  @override
  State<_Mark> createState() => _MarkState();
}

class _MarkState extends State<_Mark> {
  /// Read only for a hidden listing. An account may read its own suspension.
  late final Stream<Suspension?> _suspension = context.services.users.watchSuspension(widget.ownerId);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final status = context.watch<VerificationCubit?>()?.state.status ?? VerificationStatus.none;
    return StreamBuilder<Suspension?>(
      stream: _suspension,
      builder: (context, suspension) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Pill(
            label: l.listingHiddenFromStudents,
            icon: Icons.visibility_off_outlined,
            background: p.dangerSoft,
            foreground: p.dangerText,
          ),
          // Neither is named while the records are still being read.
          for (final reason in HiddenReason.of(isSuspended: suspension.data != null, status: status))
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                switch (reason) {
                  HiddenReason.suspended => l.listingHiddenSuspended,
                  HiddenReason.revoked => l.listingHiddenRevoked,
                  HiddenReason.expired => l.listingHiddenExpired,
                },
                style: TextStyle(fontSize: 14, color: p.textSecondary),
              ),
            ),
        ],
      ),
    );
  }
}
