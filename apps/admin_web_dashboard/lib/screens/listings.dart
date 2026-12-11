import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../widgets/admin_ui.dart';
import '../widgets/inspection_dialog.dart';

/// Every listing, a page at a time (featured first, then newest). Admins can feature or unfeature a
/// listing, mark it inspected or remove the mark, or delete it.
class ListingsScreen extends StatefulWidget {
  const ListingsScreen({super.key, required this.services, required this.adminId});

  final UniStayServices services;
  final String adminId;

  @override
  State<ListingsScreen> createState() => _ListingsScreenState();
}

class _ListingsScreenState extends State<ListingsScreen> {
  static const _pageSize = 20;

  final _items = <Property>[];

  /// Featured flags changed on this screen; the stored listing is not reloaded.
  final _featured = <String, bool>{};
  final _busy = <String>{};

  /// Listings whose details are open.
  final _expanded = <String>{};
  String _query = '';

  /// `null` shows every availability.
  AvailabilityStatus? _availability;
  Object? _cursor;

  /// The server may return an empty page that still has more, so the list keeps offering "Load more".
  bool _hasMore = true;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.services.properties.moderationPage(cursor: _cursor, limit: _pageSize);
      if (!mounted) return;
      setState(() {
        _items.addAll(page.items);
        _cursor = page.cursor;
        _hasMore = page.hasMore;
      });
    } catch (_) {
      if (mounted) setState(() => _error = context.l10n.adminListingsLoadFailed);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _isFeatured(Property property) => _featured[property.id] ?? property.featured;

  Future<void> _toggleFeatured(Property property) async {
    final next = !_isFeatured(property);
    setState(() => _busy.add(property.id));
    try {
      await widget.services.properties.setFeatured(property.id, next);
      await logAction(widget.services, widget.adminId,
          next ? AdminAction.listingFeatured : AdminAction.listingUnfeatured, property.id, property.title);
      if (mounted) {
        setState(() => _featured[property.id] = next);
        showToast(context, next ? context.l10n.adminListingFeatured : context.l10n.adminListingUnfeatured);
      }
    } catch (_) {
      if (mounted) showToast(context, context.l10n.adminListingUpdateFailed, ToastType.error);
    } finally {
      if (mounted) setState(() => _busy.remove(property.id));
    }
  }

  Future<void> _markInspected(Property property) async {
    final mark = await askForInspection(context, now: DateTime.now());
    if (mark == null || !mounted) return;
    await _saveInspection(property, mark);
  }

  Future<void> _removeInspection(Property property) async {
    final confirmed = await showConfirmDialog(
      context,
      title: context.l10n.adminRemoveInspectionTitle,
      message: context.l10n.adminRemoveInspectionMessage(context.inSentence(property.title)),
      confirmLabel: context.l10n.adminRemoveInspection,
      danger: true,
    );
    if (!confirmed || !mounted) return;
    await _saveInspection(property, null);
  }

  /// Saves [mark] (null removes the mark); the repository logs it in the same write.
  Future<void> _saveInspection(Property property, Inspection? mark) async {
    setState(() => _busy.add(property.id));
    try {
      await widget.services.admin.setInspection(property, mark, adminId: widget.adminId);
      if (mounted) {
        _replace(property.id, (stored) => stored.copyWith(inspection: () => mark));
        showToast(
            context, mark == null ? context.l10n.adminInspectionRemoved : context.l10n.adminListingInspected);
      }
    } on AppFailure catch (e) {
      if (!mounted) return;
      showToast(context, failureText(context.l10n, e), ToastType.error);
      if (e.code == FailureCodes.listingChanged) await _reload(property.id);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.adminListingUpdateFailed, ToastType.error);
    } finally {
      if (mounted) setState(() => _busy.remove(property.id));
    }
  }

  void _replace(String id, Property Function(Property stored) change) => setState(() {
        final i = _items.indexWhere((p) => p.id == id);
        if (i >= 0) _items[i] = change(_items[i]);
      });

  /// Shows the listing as it is stored now, with its details, so that it can be checked again.
  Future<void> _reload(String id) async {
    try {
      final fresh = await widget.services.properties.getById(id);
      if (!mounted || fresh == null) return;
      _featured.remove(id);
      _expanded.add(id);
      _replace(id, (_) => fresh);
    } catch (_) {
      // The old copy stays: marking it is refused again.
    }
  }

  Future<void> _delete(Property property) async {
    final confirmed = await showConfirmDialog(
      context,
      title: context.l10n.adminDeleteListingTitle,
      message: context.l10n.adminDeleteListingMessage(context.inSentence(property.title)),
      confirmLabel: context.l10n.commonDelete,
      danger: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy.add(property.id));
    try {
      await widget.services.properties.delete(property);
      await logAction(
          widget.services, widget.adminId, AdminAction.listingDeleted, property.id, property.title);
      if (mounted) {
        setState(() => _items.removeWhere((p) => p.id == property.id));
        showToast(context, context.l10n.adminListingDeleted);
      }
    } catch (_) {
      if (mounted) showToast(context, context.l10n.adminListingDeleteFailed, ToastType.error);
    } finally {
      if (mounted) setState(() => _busy.remove(property.id));
    }
  }

  Widget _footer() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Text(_error!, style: TextStyle(color: context.palette.dangerText)),
            const SizedBox(height: 8),
            SmallButton(
              label: context.l10n.commonTryAgain,
              onPressed: _loadMore,
              background: AppColors.primary,
              foreground: Colors.white,
            ),
          ],
        ),
      );
    }
    if (!_hasMore) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Center(
        child: SmallButton(
          label: context.l10n.commonLoadMore,
          onPressed: _loadMore,
          background: AppColors.primary,
          foreground: Colors.white,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty && _loading) return LoadingState(label: context.l10n.commonLoadingDots);
    if (_items.isEmpty && _error != null) {
      return PageState(
        child: ErrorState(
          title: context.l10n.adminListingsLoadFailed,
          retryLabel: context.l10n.commonTryAgain,
          onRetry: _loadMore,
        ),
      );
    }
    if (_items.isEmpty && !_hasMore) {
      return EmptyState(icon: Icons.apartment_outlined, title: context.l10n.adminNoListings);
    }
    final p = context.palette;
    final l = context.l10n;
    // Search and filters narrow what is loaded; "Load more" brings in further pages.
    final shown = [
      for (final x in _items)
        if ((_availability == null || x.availability == _availability) &&
            matchesQuery(_query, [x.title, x.area, x.address, x.landlordName, x.university]))
          x,
    ];
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: shown.length + 2,
      itemBuilder: (context, i) {
        if (i == 0) {
          return AdminBody(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AdminSearchField(hint: l.adminSearchListings, onChanged: (v) => setState(() => _query = v)),
                  const SizedBox(height: 10),
                  FilterPills<AvailabilityStatus?>(
                    selected: _availability,
                    onSelected: (a) => setState(() => _availability = a),
                    options: [
                      (null, l.commonAll),
                      for (final a in AvailabilityStatus.values) (a, a.localized(l)),
                    ],
                  ),
                  if (shown.isEmpty && _items.isNotEmpty)
                    EmptyState(icon: Icons.search_off, title: l.adminNoListingsMatch),
                ],
              ),
            ),
          );
        }
        if (i == shown.length + 1) return _footer();
        final property = shown[i - 1];
        final busy = _busy.contains(property.id);
        final featured = _isFeatured(property);
        final expanded = _expanded.contains(property.id);
        final inspection = property.inspection;
        return AdminBody(
          child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: UserText(
                        property.title,
                        style: TextStyle(fontWeight: FontWeight.w700, color: p.textPrimary),
                      ),
                    ),
                    if (featured)
                      Pill(
                        label: context.l10n.badgeFeatured,
                        background: AppColors.primary,
                        foreground: Colors.white,
                      ),
                  ],
                ),
                if (inspection != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: InspectedBadge(label: inspectedText(l, inspection)),
                  ),
                if (property.hidden)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: DangerPill(l.listingHiddenFromStudents),
                  ),
                const SizedBox(height: 4),
                Text(
                  context.l10n.adminListingPrice(
                      context.inSentence(property.address), formatEgp(property.monthlyRent)),
                  style: TextStyle(color: p.textBody),
                ),
                const SizedBox(height: 2),
                Text(
                  context.l10n.adminListingMeta(
                    context.inSentence(property.landlordName),
                    formatRating(property.rating),
                    formatNumber(property.reviewCount),
                    formatNumber(property.views),
                  ),
                  style: TextStyle(fontSize: 14, color: p.textSecondary),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SmallButton(
                      label: featured ? context.l10n.adminUnfeature : context.l10n.adminFeature,
                      onPressed: busy ? null : () => _toggleFeatured(property),
                      background: AppColors.primary,
                      foreground: Colors.white,
                    ),
                    SmallButton(
                      label: inspection == null ? l.adminMarkInspected : l.adminRemoveInspection,
                      onPressed: busy
                          ? null
                          : () => inspection == null ? _markInspected(property) : _removeInspection(property),
                      background: p.chip,
                      foreground: p.textPrimary,
                    ),
                    SmallButton(
                      label: context.l10n.commonDelete,
                      onPressed: busy ? null : () => _delete(property),
                      background: AppColors.rose600,
                      foreground: Colors.white,
                    ),
                    SmallButton(
                      label: expanded ? l.adminHideDetails : l.adminShowDetails,
                      onPressed: () => setState(() =>
                          expanded ? _expanded.remove(property.id) : _expanded.add(property.id)),
                      background: p.chip,
                      foreground: p.textPrimary,
                    ),
                  ],
                ),
                AnimatedSize(
                  duration: motionDuration(context, const Duration(milliseconds: 220)),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: expanded
                      ? ListingDetails(property: property, services: widget.services)
                      : const SizedBox(width: double.infinity),
                ),
              ],
            ),
          ),
          ),
        );
      },
    );
  }
}

/// The listing's phone number, which is stored apart from it. A listing saved before then still
/// carries its own. Nothing when there is none or it cannot be read.
class _PhoneRow extends StatefulWidget {
  const _PhoneRow({super.key, required this.property, required this.services});

  final Property property;
  final UniStayServices services;

  @override
  State<_PhoneRow> createState() => _PhoneRowState();
}

class _PhoneRowState extends State<_PhoneRow> {
  late final Future<String> _phone = _read();

  Future<String> _read() async {
    var stored = '';
    try {
      stored = await widget.services.properties.contactPhone(widget.property.id) ?? '';
    } catch (_) {}
    return stored.isNotEmpty ? stored : widget.property.landlordPhone;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
        future: _phone,
        builder: (context, snapshot) {
          final phone = snapshot.data ?? '';
          return phone.isEmpty
              ? const SizedBox.shrink()
              : InfoRow(label: context.l10n.adminUserPhone, value: phone);
        },
      );
}

/// Everything a moderator checks on a listing: photos, terms, rules and the landlord.
class ListingDetails extends StatelessWidget {
  const ListingDetails({super.key, required this.property, required this.services});

  final Property property;
  final UniStayServices services;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (property.photos.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final url in property.photos)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.network(
                        url,
                        width: 150,
                        height: 100,
                        fit: BoxFit.cover,
                        // Decoded at the size shown.
                        cacheWidth: (150 * MediaQuery.devicePixelRatioOf(context) * 1.5).round(),
                        errorBuilder: (_, __, ___) => Container(
                          width: 150,
                          height: 100,
                          color: p.chip,
                          child: Icon(Icons.broken_image_outlined, color: p.textMuted),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          InfoRow(label: l.adminUserUniversity, value: universityLabel(l, property.university)),
          InfoRow(label: l.adminListingType, value: property.type.localized(l)),
          InfoRow(label: l.adminListingAvailability, value: property.availability.localized(l)),
          InfoRow(label: l.adminListingDeposit, value: formatEgp(property.deposit)),
          _PhoneRow(key: ValueKey(property.id), property: property, services: services),
          if (property.inspection case final mark? when mark.note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(l.detailInspectionNote(context.inSentence(mark.note)), style: TextStyle(fontSize: 14, color: p.textBody)),
            ),
          if (property.description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: UserText(property.description, style: TextStyle(fontSize: 14, color: p.textBody)),
            ),
          if (property.rules.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              // The bullet is on the layout's side; each rule reads in its own direction.
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final rule in property.rules)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('• ', style: TextStyle(fontSize: 14, color: p.textBody)),
                        Expanded(child: UserText(rule, style: TextStyle(fontSize: 14, color: p.textBody))),
                      ],
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
