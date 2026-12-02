import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';

import '../state/user_list_cubit.dart';
import '../widgets/blocking.dart';

/// Everyone the user blocked, newest first, each with Unblock. Opened from Profile.
class BlockedPeopleScreen extends StatelessWidget {
  const BlockedPeopleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final live = context.watch<BlockedCubit>().state;
    final people = [...live.items]..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return Scaffold(
      backgroundColor: p.background,
      appBar: SubHeader(title: l.blockedPeopleTitle),
      body: live.loading && people.isEmpty
          ? LoadingState(label: l.commonLoadingDots)
          : people.isEmpty
              ? PageState(
                  child: live.error == null
                      ? EmptyState(icon: Icons.block_rounded, title: l.blockedPeopleEmpty)
                      : ErrorState(
                          title: l.blockedPeopleLoadFailed,
                          retryLabel: l.commonRetry,
                          onRetry: context.read<BlockedCubit>().retry,
                        ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: people.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final person = people[i];
                    return SurfaceCard(
                      key: ValueKey(person.id),
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          InitialsAvatar(name: personNameText(l, person.name), size: 40),
                          const SizedBox(width: 12),
                          Expanded(
                            child: UserText(
                              personNameText(l, person.name),
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textPrimary),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.4),
                            child: SmallButton(
                              label: l.unblockAction,
                              // The screen's context: the row is gone once the block is lifted.
                              onPressed: () => unblockUser(context, person),
                              background: p.primarySoft,
                              foreground: p.primaryText,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}
