import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

/// What a student may browse: [listings] without those of landlords the student blocked, and
/// without those hidden from students ([Property.hidden]). Every list of listings to browse goes
/// through this. The saved listings and the history pass [keepHidden]: a hidden one stays there,
/// shown as not available. For use in `build`: the caller rebuilds when the block list changes.
List<Property> browsableListings(BuildContext context, Iterable<Property> listings, {bool keepHidden = false}) {
  final blocked = context.watch<BlockedCubit>().ids;
  return [
    for (final p in listings)
      if (!blocked.contains(p.landlordId) && (keepHidden || !p.hiddenFromStudents)) p,
  ];
}

/// The block on the landlord of [listing], or null when there is none. For use in `build`.
BlockedUser? blockOnLandlord(BuildContext context, Property listing) =>
    context.watch<BlockedCubit>().state.items.where((b) => b.id == listing.landlordId).firstOrNull;

/// Stands where the ways to book or contact would be, on a listing hidden from students.
class NotAvailableNotice extends StatelessWidget {
  const NotAvailableNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.visibility_off_outlined, size: 18, color: p.textSecondary),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.l10n.listingNotAvailableNow,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
              const SizedBox(height: 2),
              Text(context.l10n.listingNotAvailableNote, style: TextStyle(fontSize: 14, color: p.textSecondary)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Stands where the ways to contact a blocked landlord would be, with Unblock.
class BlockedLandlordNotice extends StatelessWidget {
  const BlockedLandlordNotice({super.key, required this.block, required this.screen});

  final BlockedUser block;

  /// The screen's context, which shows the confirmation: this notice is gone once the block is lifted.
  final BuildContext screen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        Icon(Icons.block_rounded, size: 18, color: p.dangerText),
        const SizedBox(width: 8),
        Expanded(
          child: Text(context.l10n.detailLandlordBlocked,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textPrimary)),
        ),
        const SizedBox(width: 8),
        TextButton(
          onPressed: () => unblockUser(screen, block),
          child: Text(context.l10n.unblockAction),
        ),
      ],
    );
  }
}
