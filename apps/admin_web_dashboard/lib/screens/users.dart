import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../widgets/admin_ui.dart';
import 'user_detail.dart';

enum _UserFilter { all, students, landlords, suspended }

/// Every account, searchable and filterable. Selecting one opens its detail.
class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key, required this.services, required this.adminId});

  final UniStayServices services;
  final String adminId;

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  List<AdminUser>? _users;
  bool _failed = false;
  String _query = '';
  _UserFilter _filter = _UserFilter.all;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({String? query}) async {
    final generation = ++_loadGeneration;
    if (mounted) setState(() => _failed = false);
    try {
      final users =
          await widget.services.admin.users(limit: 200, query: query ?? _query);
      if (mounted && generation == _loadGeneration) {
        setState(() => _users = users);
      }
    } catch (_) {
      if (mounted && generation == _loadGeneration) {
        setState(() => _failed = true);
      }
    }
  }

  bool _passes(AdminUser u) =>
      switch (_filter) {
        _UserFilter.all => true,
        _UserFilter.students => u.profile.role == UserRole.student,
        _UserFilter.landlords => u.profile.role == UserRole.landlord,
        _UserFilter.suspended => u.isSuspended,
      } &&
      matchesQuery(_query, [u.profile.name, u.profile.email, u.profile.phone]);

  void _search(String query) {
    setState(() {
      _query = query;
      _users = null;
      _failed = false;
    });
    _load(query: query);
  }

  Future<void> _open(AdminUser user) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => UserDetailDialog(
          services: widget.services, adminId: widget.adminId, user: user),
    );
    if (changed == true && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final users = _users;
    if (_failed) {
      return PageState(
        child: ErrorState(
            title: l.adminUsersLoadFailed,
            retryLabel: l.commonTryAgain,
            onRetry: _load),
      );
    }
    if (users == null) return LoadingState(label: l.commonLoadingDots);
    final shown = users.where(_passes).toList();
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: shown.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return AdminBody(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AdminHeader(
                  text: l.adminUsersSubtitle,
                  actions: [
                    IconButton(
                        icon: const Icon(Icons.refresh),
                        tooltip: l.commonRefresh,
                        onPressed: _load),
                  ],
                ),
                const SizedBox(height: 8),
                AdminSearchField(hint: l.adminSearchUsers, onChanged: _search),
                const SizedBox(height: 10),
                FilterPills<_UserFilter>(
                  selected: _filter,
                  onSelected: (f) => setState(() => _filter = f),
                  options: [
                    (_UserFilter.all, l.commonAll),
                    (_UserFilter.students, l.adminFilterStudents),
                    (_UserFilter.landlords, l.adminFilterLandlords),
                    (_UserFilter.suspended, l.adminFilterSuspended),
                  ],
                ),
                const SizedBox(height: 12),
                if (shown.isEmpty)
                  EmptyState(icon: Icons.people_outline, title: l.adminNoUsers),
              ],
            ),
          );
        }
        final user = shown[i - 1];
        return AdminBody(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _UserRow(user: user, onTap: () => _open(user)),
          ),
        );
      },
    );
  }
}

class _UserRow extends StatelessWidget {
  const _UserRow({required this.user, required this.onTap});

  final AdminUser user;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final pills = [
      NeutralPill(user.profile.role.localized(l)),
      if (user.status != VerificationStatus.none) VerificationPill(user.status),
      if (user.isSuspended) DangerPill(l.adminSuspended),
    ];
    return SurfaceCard(
      onTap: onTap,
      child: Row(
        children: [
          InitialsAvatar(name: user.profile.name, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                UserText(personNameText(l, user.profile.name),
                    style: TextStyle(
                        fontWeight: FontWeight.w700, color: p.textPrimary)),
                Text(user.profile.email,
                    style: TextStyle(fontSize: 14, color: p.textSecondary)),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 4, children: pills),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: p.textMuted),
        ],
      ),
    );
  }
}
