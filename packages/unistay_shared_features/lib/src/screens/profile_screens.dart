import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../shell/app_root.dart';
import '../shell/routes.dart';
import '../state/user_list_cubit.dart';
import '../widgets/university_picker.dart';
import '../state/verification_cubit.dart';

/// The push switch. The stored preference belongs to the account and is saved only when it changes. A device that
/// refuses notifications, or fails to register, shows Off for this device and keeps the stored preference as it was.
class _PushRow extends StatefulWidget {
  const _PushRow({required this.me});

  final UserProfile me;

  @override
  State<_PushRow> createState() => _PushRowState();
}

class _PushRowState extends State<_PushRow> {
  bool _blocked = false;

  /// Set when turning push on failed on this device. Only this device shows Off; nothing is saved.
  bool _deviceFailed = false;

  @override
  void initState() {
    super.initState();
    _checkBlocked();
  }

  bool get _on => widget.me.pushEnabled && !_blocked && !_deviceFailed;

  Future<void> _checkBlocked() async {
    final blocked = await context.services.push.isPermissionBlocked();
    if (mounted && blocked != _blocked) setState(() => _blocked = blocked);
  }

  Future<void> _toggle() async {
    final me = widget.me;
    final session = context.read<SessionCubit>();
    final l = context.l10n;
    if (_on) {
      session.updateProfile(me.copyWith(pushEnabled: false));
      showToast(context, l.profilePushMuted, ToastType.info);
      return;
    }
    // An unverified account keeps the preference; pushes start on this device once the email is verified.
    if (!context.services.auth.isEmailVerified) {
      session.updateProfile(me.copyWith(pushEnabled: true));
      showToast(context, l.profilePushVerifyFirst, ToastType.info);
      return;
    }
    // Turning on: the device decides. The setting is saved only when this device registered.
    final outcome = await context.services.push.enable(me.id);
    if (!mounted) return;
    if (outcome == PushOutcome.registered) {
      setState(() {
        _blocked = false;
        _deviceFailed = false;
      });
      session.updateProfile(me.copyWith(pushEnabled: true));
      showToast(context, l.profilePushEnabled, ToastType.info);
      return;
    }
    setState(() {
      _blocked = outcome == PushOutcome.denied;
      _deviceFailed = true;
    });
    showToast(
      context,
      outcome == PushOutcome.denied ? l.pushBlocked : l.pushUnavailable,
      ToastType.error,
    );
  }

  @override
  Widget build(BuildContext context) => ProfileRow(
        icon: Icons.notifications_active_outlined,
        label: context.l10n.profilePushNotifications,
        badge: _on ? context.l10n.commonOn : context.l10n.commonOff,
        onTap: _toggle,
      );
}

class ProfileMenuEntry {
  const ProfileMenuEntry({required this.icon, required this.label, required this.onTap, this.badge});
  final IconData icon;
  final String label;
  final String? badge;
  final VoidCallback onTap;
}

/// Blue-header profile with menu rows. Each app adds its own [roleEntries]
/// (student: bookings, saved, recently viewed; landlord: dashboard, ...).
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.roleEntries});

  final List<ProfileMenuEntry> Function(BuildContext context, UserProfile me) roleEntries;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final me = context.watch<SessionCubit>().state.profile;
    final settings = context.watch<SettingsCubit>().state;
    final unread = context.watch<NotificationsCubit>().unread;
    final verification = context.watch<VerificationCubit?>()?.state;
    if (me == null) return const SizedBox.shrink();
    final auth = context.services.auth;
    final verifiedLabel = !auth.isEmailVerified
        ? null
        : Catalog.isUniversityEmail(auth.currentEmail ?? '') ? context.l10n.profileVerifiedStudent : context.l10n.profileVerified;

    return Scaffold(
      backgroundColor: p.background,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          Container(
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 6, offset: const Offset(0, 3))],
            ),
            padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 32, 20, 28),
            child: Row(
              children: [
                InitialsAvatar(
                  name: me.name,
                  url: me.avatarUrl,
                  size: 64,
                  background: AppColors.primary,
                  foreground: Colors.white,
                  border: Colors.white,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      UserText(me.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                      Text(me.email,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 14)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SmallButton(
                            label: context.l10n.profileEdit,
                            onPressed: () => context.push(SharedRoutes.editProfile),
                            background: Colors.black.withValues(alpha: 0.2),
                            foreground: Colors.white,
                            radius: 999,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                          ),
                          Pill(
                            label: me.role.localized(context.l10n),
                            uppercase: true,
                            background: Colors.black.withValues(alpha: 0.2),
                            foreground: Colors.white,
                            fontSize: 12,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          ),
                          if (verifiedLabel != null)
                            Pill(
                              label: verifiedLabel,
                              background: Colors.black.withValues(alpha: 0.2),
                              foreground: Colors.white,
                              fontSize: 12,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _ProfileGroup(
                  title: context.l10n.profileGroupActivity,
                  rows: [
                    for (final e in roleEntries(context, me))
                      ProfileRow(icon: e.icon, label: e.label, badge: e.badge, onTap: e.onTap),
                    ProfileRow(
                      icon: Icons.notifications_none_rounded,
                      label: context.l10n.notificationsTitle,
                      badge: unread > 0 ? '$unread' : null,
                      onTap: () => context.push(SharedRoutes.notifications),
                    ),
                    ProfileRow(
                      icon: Icons.verified_user_outlined,
                      label: context.l10n.verificationTitle,
                      badge: verification == null || verification.loading || verification.failed
                          ? null
                          : verification.currentStatus.localized(context.l10n),
                      onTap: () => context.push(SharedRoutes.verification),
                    ),
                  ],
                ),
                _ProfileGroup(
                  title: context.l10n.profileGroupPreferences,
                  rows: [
                    _PushRow(me: me),
                    ProfileRow(
                      icon: Icons.language_rounded,
                      label: context.l10n.profileLanguage,
                      onTap: () => context.read<SettingsCubit>().toggleLanguage(),
                    ),
                    ProfileRow(
                      icon: settings.darkMode ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                      label: context.l10n.profileDarkMode,
                      badge: settings.darkMode ? context.l10n.commonOn : context.l10n.commonOff,
                      onTap: () => context.read<SettingsCubit>().toggleDarkMode(),
                    ),
                    ProfileRow(
                      icon: Icons.block_rounded,
                      label: context.l10n.blockedPeopleTitle,
                      onTap: () => context.push(SharedRoutes.blockedPeople),
                    ),
                  ],
                ),
                _ProfileGroup(
                  title: context.l10n.profileGroupSupport,
                  rows: [
                    ProfileRow(
                      icon: Icons.help_outline_rounded,
                      label: context.l10n.profileHelpSupport,
                      onTap: () => context.push(SharedRoutes.help),
                    ),
                    ProfileRow(
                      icon: Icons.description_outlined,
                      label: context.l10n.profileTermsPrivacy,
                      onTap: () => context.push(SharedRoutes.legal),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                _ActionRow(
                  icon: Icons.logout_rounded,
                  label: context.l10n.profileLogout,
                  background: p.surface,
                  foreground: p.textBody,
                  border: p.border,
                  onTap: () => _signOut(context),
                ),
                const SizedBox(height: 8),
                _ActionRow(
                  icon: Icons.delete_outline_rounded,
                  label: context.l10n.profileDeleteAccount,
                  background: p.dangerSoft,
                  foreground: p.dangerText,
                  onTap: () => _deleteAccount(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Asks first when signing out would lose changes that never reached the server.
  Future<void> _signOut(BuildContext context) async {
    final actions = context.services.actions;
    if (await actions.hasUnsentChanges()) {
      if (!context.mounted) return;
      final ok = await showConfirmDialog(
        context,
        title: context.l10n.logoutUnsentTitle,
        message: context.l10n.logoutUnsentBody,
        confirmLabel: context.l10n.logoutUnsentConfirm,
        danger: true,
      );
      if (!ok) return;
    }
    await actions.signOut();
    if (context.mounted) showToast(context, context.l10n.profileLoggedOut, ToastType.info);
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final ok = await showConfirmDialog(
      context,
      title: context.l10n.profileDeleteAccount,
      message: context.l10n.profileDeleteConfirm,
      confirmLabel: context.l10n.profileDeleteAccount,
      danger: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await context.services.auth.deleteAccount();
      if (context.mounted) showToast(context, context.l10n.profileAccountDeleted, ToastType.info);
    } on AppFailure catch (e) {
      if (context.mounted) showToast(context, failureText(context.l10n, e), ToastType.error);
    } catch (_) {
      if (context.mounted) showToast(context, context.l10n.profileDeleteFailed, ToastType.error);
    }
  }
}

/// A titled set of profile rows.
class _ProfileGroup extends StatelessWidget {
  const _ProfileGroup({required this.title, required this.rows});

  final String title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 4, top: 20, bottom: 10),
              child: Text(title,
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w800, color: context.palette.textSecondary)),
            ),
          ),
          for (final (i, row) in rows.indexed)
            Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : 10), child: row),
        ],
      );
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    required this.onTap,
    this.border,
  });

  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;
  final Color? border;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: border == null ? BorderSide.none : BorderSide(color: border!),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(icon, size: 18, color: foreground),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(label,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: foreground)),
                ),
              ],
            ),
          ),
        ),
      );
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final UserProfile _me = context.me;
  late final _name = TextEditingController(text: _me.name);
  late final _phone = TextEditingController(text: _me.phone);
  late final _budget = TextEditingController(text: _me.hasBudget ? '${_me.budget}' : '');
  final _newPass = TextEditingController();
  late String _university = Catalog.selectableUniversities.contains(_me.university)
      ? _me.university
      : Catalog.defaultUniversity;
  late GenderPref _roommateGender = _me.preferredGender;

  /// `null` means "Any".
  late PropertyType? _propertyType = _me.preferredType;
  static final List<PropertyType?> _propertyTypeOptions = <PropertyType?>[null, ...PropertyType.values];
  bool _busy = false;
  bool _photoBusy = false;

  /// Picks a picture (gallery or camera), stores it and puts it on the profile at once. [remove] takes it off.
  Future<void> _changePhoto() async {
    final ar = context.l10n.localeName.startsWith('ar');
    final current = context.read<SessionCubit>().state.profile ?? _me;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(ar ? 'اختيار من المعرض' : 'Choose from gallery'),
              onTap: () => Navigator.pop(sheet, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(ar ? 'التقاط صورة' : 'Take a photo'),
              onTap: () => Navigator.pop(sheet, 'camera'),
            ),
            if (current.avatarUrl != null && current.avatarUrl!.isNotEmpty)
              ListTile(
                leading: Icon(Icons.delete_outline_rounded, color: context.palette.dangerText),
                title: Text(ar ? 'حذف الصورة' : 'Remove photo', style: TextStyle(color: context.palette.dangerText)),
                onTap: () => Navigator.pop(sheet, 'remove'),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    final session = context.read<SessionCubit>();
    final actions = context.services.actions;
    final failed = ar ? 'تعذّر تحديث الصورة. حاول مرة أخرى.' : 'The photo could not be updated. Try again.';
    setState(() => _photoBusy = true);
    try {
      UserProfile updated;
      if (choice == 'remove') {
        updated = current.copyWith(clearAvatarUrl: true);
      } else {
        final file = await ImagePicker().pickImage(
          source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
          maxWidth: 800,
          maxHeight: 800,
          imageQuality: 85,
        );
        if (file == null) return;
        final url = await actions.uploadAvatar(current.id, bytes: await file.readAsBytes(), fileName: file.name);
        updated = current.copyWith(avatarUrl: url);
      }
      await session.updateProfile(updated);
      // A landlord's listings carry the picture too.
      await actions.syncListingContact(updated);
      if (mounted) showToast(context, ar ? 'تم تحديث الصورة' : 'Photo updated');
    } on AppFailure catch (e) {
      if (mounted) showToast(context, failureText(context.l10n, e), ToastType.error);
    } catch (_) {
      if (mounted) showToast(context, failed, ToastType.error);
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _budget.dispose();
    _newPass.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final name = _name.text.trim();
    if (name.length < 2 || name.length > 80) {
      showToast(context, context.l10n.profileNameInvalid, ToastType.error);
      return;
    }
    // Only students have a budget field; landlords keep their stored value.
    // It may be left empty.
    final budget = _me.isLandlord ? null : UserProfile.parseBudget(_budget.text);
    if (!_me.isLandlord && budget == null) {
      showToast(context, context.l10n.profileBudgetInvalid, ToastType.error);
      return;
    }
    final newPass = _newPass.text;
    if (newPass.isNotEmpty && newPass.length < 6) {
      showToast(context, context.l10n.failureWeakPassword, ToastType.error);
      return;
    }
    setState(() => _busy = true);
    final session = context.read<SessionCubit>();
    final current = session.state.profile ?? _me;
    final updated = current.copyWith(
      name: name,
      phone: _phone.text.trim(),
      university: _university,
      budget: budget ?? current.budget,
      preferredGender: _roommateGender,
      preferredType: _propertyType,
      clearPreferredType: _propertyType == null,
    );
    final actions = context.services.actions;
    try {
      await session.updateProfile(updated);
      final notUpdated = await actions.syncListingContact(updated);
      var passwordChanged = false;
      if (newPass.isNotEmpty) {
        await actions.changePassword(updated, newPass);
        passwordChanged = true;
      }
      if (!mounted) return;
      showToast(
        context,
        passwordChanged ? context.l10n.profileUpdatedWithPassword : context.l10n.profileUpdated,
      );
      if (notUpdated == null || notUpdated.isNotEmpty) {
        // Saving is over: nothing spins behind the report.
        setState(() => _busy = false);
        await _reportContact(notUpdated);
      }
      if (mounted) context.pop();
    } on AppFailure catch (e) {
      if (mounted) showToast(context, failureText(context.l10n, e), ToastType.error);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.profileSaveFailed, ToastType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Tells a landlord that listings still show the old contact details: those named in [titles], or
  /// any of them when it is null. Stays until it is closed.
  Future<void> _reportContact(List<String>? titles) {
    final l = context.l10n;
    return showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(l.profileContactNotUpdatedTitle),
        content: SingleChildScrollView(
          child: Text(titles == null
              ? l.profileContactNotUpdatedAll
              : l.profileContactNotUpdated(
                  titles.map(dialog.inSentence).join(l.localeName == 'ar' ? '، ' : ', '))),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(),
            child: Text(MaterialLocalizations.of(dialog).okButtonLabel),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      backgroundColor: p.surface,
      appBar: SubHeader(title: context.l10n.profileEdit),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(child: _AvatarEditor(profile: context.watch<SessionCubit>().state.profile ?? _me, busy: _photoBusy, onTap: _changePhoto)),
          const SizedBox(height: 20),
          UniTextField(controller: _name, label: context.l10n.authFullName, maxLength: 80),
          const SizedBox(height: 16),
          UniTextField(
            controller: _phone,
            label: context.l10n.profilePhone,
            keyboardType: TextInputType.phone,
            maxLength: 20,
          ),
          if (!_me.isLandlord) ...[
            const SizedBox(height: 16),
            UniversityField(
              label: context.l10n.profileUniversity,
              value: _university,
              onChanged: (u) => setState(() => _university = u),
            ),
            const SizedBox(height: 16),
            UniTextField(
              controller: _budget,
              label: context.l10n.profileBudget,
              hint: context.l10n.profileBudgetHint,
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 16),
            UniDropdown<GenderPref>(
              label: context.l10n.profileRoommateGender,
              value: _roommateGender,
              items: GenderPref.values,
              labelOf: (g) => g.localized(context.l10n),
              onChanged: (g) => setState(() => _roommateGender = g),
            ),
            const SizedBox(height: 16),
            UniDropdown<PropertyType?>(
              label: context.l10n.profilePropertyType,
              value: _propertyType,
              items: _propertyTypeOptions,
              labelOf: (t) => t?.localized(context.l10n) ?? context.l10n.commonAny,
              onChanged: (t) => setState(() => _propertyType = t),
            ),
          ],
          const SizedBox(height: 16),
          UniTextField(
            controller: _newPass,
            label: context.l10n.profileNewPassword,
            hint: context.l10n.profileNewPasswordHint,
            obscureText: true,
          ),
          const SizedBox(height: 20),
          PrimaryButton(label: context.l10n.profileSaveChanges, loading: _busy, onPressed: _save, fontSize: 14),
        ],
      ),
    );
  }
}

class LegalScreen extends StatefulWidget {
  const LegalScreen({super.key});

  @override
  State<LegalScreen> createState() => _LegalScreenState();
}

class _LegalScreenState extends State<LegalScreen> {
  bool _terms = true;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final sections = _terms
        ? [
            (heading: l.legalTermsHeading1, body: l.legalTerms1),
            (heading: l.legalTermsHeading2, body: l.legalTerms2),
            (heading: l.legalTermsHeading3, body: l.legalTerms3),
            (heading: l.legalTermsHeading4, body: l.legalTerms4),
            (heading: l.legalTermsHeading5, body: l.legalTerms5),
          ]
        : [
            (heading: l.legalPrivacyHeading1, body: l.legalPrivacy1),
            (heading: l.legalPrivacyHeading2, body: l.legalPrivacy2),
            (heading: l.legalPrivacyHeading3, body: l.legalPrivacy3),
            (heading: l.legalPrivacyHeading4, body: l.legalPrivacy4),
            (heading: l.legalPrivacyHeading5, body: l.legalPrivacy5),
            (heading: l.legalPrivacyHeading6, body: l.legalPrivacy6),
          ];
    return Scaffold(
      backgroundColor: p.surface,
      appBar: SubHeader(title: context.l10n.profileTermsPrivacy),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          SegmentedTabs<bool>(
            value: _terms,
            options: const [true, false],
            labelOf: (t) => t ? context.l10n.legalTermsTab : context.l10n.legalPrivacyTab,
            onChanged: (v) => setState(() => _terms = v),
            height: 34,
          ),
          const SizedBox(height: 16),
          for (final s in sections) ...[
            Text(s.heading,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Text(s.body, style: TextStyle(fontSize: 14, height: 1.6, color: p.textBody)),
            ),
          ],
        ],
      ),
    );
  }
}

/// The profile picture with a camera badge: tapping it changes the picture.
class _AvatarEditor extends StatelessWidget {
  const _AvatarEditor({required this.profile, required this.busy, required this.onTap});

  final UserProfile profile;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ar = context.l10n.localeName.startsWith('ar');
    return Semantics(
      button: true,
      label: ar ? 'تغيير الصورة الشخصية' : 'Change profile photo',
      child: GestureDetector(
        onTap: busy ? null : onTap,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            InitialsAvatar(name: profile.name, url: profile.avatarUrl, size: 104),
            if (busy)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black.withValues(alpha: 0.4)),
                  child: const Center(
                    child: SizedBox.square(
                      dimension: 28,
                      child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white),
                    ),
                  ),
                ),
              ),
            PositionedDirectional(
              end: -2,
              bottom: -2,
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: context.palette.surface, width: 3),
                ),
                child: const Icon(Icons.photo_camera_rounded, size: 18, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
