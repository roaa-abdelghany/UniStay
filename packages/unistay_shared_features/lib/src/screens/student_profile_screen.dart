import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../shell/app_root.dart';
import '../state/user_list_cubit.dart';
import '../widgets/blocking.dart';

/// A student as a landlord they have contacted sees them: name, picture, university, how long they
/// have been a member and whether the account is verified, and nothing else (see [StudentCard]).
class StudentProfileScreen extends StatelessWidget {
  const StudentProfileScreen({super.key, required this.studentId});

  final String studentId;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final blocked =
        context.watch<BlockedCubit>().state.items.where((b) => b.id == studentId).firstOrNull;

    return Scaffold(
      backgroundColor: p.background,
      appBar: SubHeader(title: l.studentProfileTitle),
      // A block closes the profile. The card is read again once it is lifted.
      body: blocked != null
          ? _Message(
              icon: Icons.block_rounded,
              title: l.blockedBanner(context.inSentence(personNameText(l, blocked.name))),
              actionLabel: l.unblockAction,
              onAction: () => unblockUser(context, blocked),
            )
          : _CardLoader(key: ValueKey(studentId), studentId: studentId),
    );
  }
}

/// Reads the card once, with a retry.
class _CardLoader extends StatefulWidget {
  const _CardLoader({super.key, required this.studentId});

  final String studentId;

  @override
  State<_CardLoader> createState() => _CardLoaderState();
}

class _CardLoaderState extends State<_CardLoader> {
  late Future<StudentCard?> _card = _read();

  Future<StudentCard?> _read() => context.services.users.studentCard(widget.studentId);

  void _retry() => setState(() {
        _card = _read();
      });

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return FutureBuilder<StudentCard?>(
      future: _card,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _Message(
            icon: Icons.cloud_off_rounded,
            title: l.studentProfileLoadFailed,
            actionLabel: l.commonRetry,
            onAction: _retry,
          );
        }
        final card = snapshot.data;
        if (card == null) {
          return _Message(
            icon: Icons.person_off_outlined,
            title: l.studentProfileUnavailable,
            subtitle: l.studentProfileUnavailableHint,
            actionLabel: l.commonRetry,
            onAction: _retry,
          );
        }
        return _CardView(card: card);
      },
    );
  }
}

/// What stands in place of the card. It scrolls when large text does not fit.
class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          EmptyState(icon: icon, title: title, subtitle: subtitle, actionLabel: actionLabel, onAction: onAction),
        ],
      );
}

class _CardView extends StatelessWidget {
  const _CardView({required this.card});

  final StudentCard card;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final name = personNameText(l, card.name);
    final rows = [
      if (card.university.isNotEmpty)
        (Icons.school_outlined, l.authUniversity, universityLabel(l, card.university)),
      if (card.memberSince > 0)
        (Icons.calendar_today_outlined, l.studentProfileMemberSince, monthYearText(l, card.memberSince)),
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SurfaceCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              InitialsAvatar(name: name, url: card.avatarUrl, size: 88),
              const SizedBox(height: 12),
              UserText(name,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: p.textPrimary)),
              if (card.verified) ...[
                const SizedBox(height: 8),
                Pill(
                  label: l.studentProfileVerified,
                  icon: Icons.verified_rounded,
                  background: p.primarySoft,
                  foreground: p.primaryText,
                ),
              ],
            ],
          ),
        ),
        if (rows.isNotEmpty) ...[
          const SizedBox(height: 12),
          SurfaceCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                for (final (i, (icon, label, value)) in rows.indexed) ...[
                  if (i > 0) Divider(height: 24, color: p.border),
                  MergeSemantics(
                    child: Row(
                      children: [
                        Icon(icon, size: 20, color: p.primaryText),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(label, style: TextStyle(fontSize: 12, color: p.textSecondary)),
                              Text(value,
                                  style: TextStyle(
                                      fontSize: 14, fontWeight: FontWeight.w600, color: p.textPrimary)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text(l.studentProfilePrivacy,
            textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: p.textSecondary)),
      ],
    );
  }
}
