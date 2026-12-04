import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../shell/app_root.dart';
import '../state/user_list_cubit.dart';

/// Unread messages for the tab badge, leaving out blocked senders.
int unreadBadge(BuildContext context) {
  final blocked = context.watch<BlockedCubit>().state.items.map((b) => b.id).toSet();
  final unread = context.watch<UnreadMessagesCubit>().state.items;
  return unread.where((m) => !blocked.contains(m.senderId)).length;
}

/// Asks, then blocks [userId]. Returns whether they are now blocked.
Future<bool> confirmBlock(BuildContext context, {required String userId, required String name}) async {
  final l = context.l10n;
  final ok = await showConfirmDialog(
    context,
    title: l.blockConfirmTitle(context.inSentence(personNameText(l, name))),
    message: l.blockConfirmBody,
    confirmLabel: l.blockAction,
    danger: true,
  );
  if (!ok || !context.mounted) return false;
  try {
    // Also answers the requests still pending between the two (see UniStayActions.blockUser).
    await context.services.actions.blockUser(context.me, otherId: userId, name: name);
    if (context.mounted) showToast(context, l.blockedDone(context.inSentence(personNameText(l, name))));
    return true;
  } catch (_) {
    if (context.mounted) showToast(context, l.blockFailed, ToastType.error);
    return false;
  }
}

Future<void> unblockUser(BuildContext context, BlockedUser user) async {
  final l = context.l10n;
  try {
    await context.services.chat.unblock(context.me.id, user.id);
    if (context.mounted) showToast(context, l.unblockedDone(context.inSentence(personNameText(l, user.name))));
  } catch (_) {
    if (context.mounted) showToast(context, l.blockFailed, ToastType.error);
  }
}

/// "Blocked people (n)" with the list to unblock from. Takes no space when nobody is blocked.
class BlockedPeopleRow extends StatelessWidget {
  const BlockedPeopleRow({super.key});

  Future<void> _open(BuildContext context) async {
    final people = context.read<BlockedCubit>().state.items;
    final chosen = await showModalCard<BlockedUser>(
      context,
      title: context.l10n.blockedPeople(people.length),
      builder: (sheet) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(sheet).size.height * 0.5),
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final b in people)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: UserText(personNameText(sheet.l10n, b.name),
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14, color: sheet.palette.textPrimary)),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(sheet).pop(b),
                      child: Text(sheet.l10n.unblockAction),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
    if (chosen != null && context.mounted) await unblockUser(context, chosen);
  }

  @override
  Widget build(BuildContext context) {
    final count = context.watch<BlockedCubit>().state.items.length;
    if (count == 0) return const SizedBox.shrink();
    return Center(
      child: TextButton.icon(
        onPressed: () => _open(context),
        icon: const Icon(Icons.block_rounded, size: 16),
        label: Text(context.l10n.blockedPeople(count)),
      ),
    );
  }
}

/// The button under a list that is read a page at a time.
class LoadMoreButton extends StatelessWidget {
  const LoadMoreButton({super.key, required this.onPressed, this.label});

  final VoidCallback onPressed;
  final String? label;

  @override
  Widget build(BuildContext context) => Center(
        child: TextButton(onPressed: onPressed, child: Text(label ?? context.l10n.commonLoadMore)),
      );
}

/// Stands above a list whose latest read failed while older entries are still shown.
class LoadFailedRow extends StatelessWidget {
  const LoadFailedRow({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          children: [
            Text(message,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: context.palette.dangerText)),
            TextButton(onPressed: onRetry, child: Text(context.l10n.commonRetry)),
          ],
        ),
      );
}
