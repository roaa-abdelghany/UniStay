import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import '../state/landlord_state.dart';
import '../widgets/hidden_listing_mark.dart';

/// One listing at a glance: its photos, its figures, how many beds are free, and the requests for it. The owner
/// edits it, opens its analytics or marks it full from here.
class PropertyOverviewScreen extends StatelessWidget {
  const PropertyOverviewScreen({super.key, required this.propertyId});

  final String propertyId;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final live = context.watch<LandlordPropertiesCubit>().state;
    final prop = context.read<LandlordPropertiesCubit>().byId(propertyId);
    if (prop == null) {
      return Scaffold(
        backgroundColor: p.background,
        appBar: SubHeader(title: l.landlordEditProperty),
        body: live.loading
            ? LoadingState(label: l.commonLoadingDots)
            : Padding(
                padding: const EdgeInsets.all(16),
                child: EmptyState(icon: Icons.apartment_rounded, title: l.landlordListingGone),
              ),
      );
    }
    return _Overview(prop: prop);
  }
}

class _Overview extends StatefulWidget {
  const _Overview({required this.prop});

  final Property prop;

  @override
  State<_Overview> createState() => _OverviewState();
}

class _OverviewState extends State<_Overview> {
  final _pages = PageController();
  int _page = 0;
  bool _busy = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _toggleAvailability() async {
    final prop = widget.prop;
    final next = prop.availability == AvailabilityStatus.fullyBooked
        ? AvailabilityStatus.available
        : AvailabilityStatus.fullyBooked;
    final beds = next == AvailabilityStatus.available && prop.availableBeds <= 0 ? 1 : null;
    setState(() => _busy = true);
    try {
      await context.services.actions.setAvailability(prop.landlordId, prop.id, next, availableBeds: beds);
      if (mounted) showToast(context, context.l10n.landlordPropertyUpdated);
    } on AppFailure catch (e) {
      if (mounted) showToast(context, failureText(context.l10n, e), ToastType.error);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.landlordUpdateListingFailed, ToastType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final ar = l.localeName.startsWith('ar');
    String t(String en, String arabic) => ar ? arabic : en;
    final prop = widget.prop;
    final blocked = context.watch<BlockedCubit>().ids;
    final requests = [
      for (final b in context.watch<LandlordBookingsCubit>().state.items)
        if (b.propertyId == prop.id && !blocked.contains(b.studentId)) b,
    ];
    final waiting = requests.where((b) => b.status == BookingStatus.pending).length;
    final full = prop.availability == AvailabilityStatus.fullyBooked;

    Widget tile(IconData icon, String value, String label, {Color? tint}) {
      final color = tint ?? p.primaryText;
      return Expanded(
        child: SurfaceCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(11)),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(height: 10),
              Text(value,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: p.textPrimary)),
              Text(label, style: TextStyle(fontSize: 12, color: p.textSecondary)),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: p.background,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          // The photos, with the way back over them.
          Stack(
            children: [
              SizedBox(
                height: 260,
                child: prop.photos.isEmpty
                    ? Container(
                        color: p.primarySoft,
                        child: Center(child: Icon(Icons.apartment_rounded, size: 64, color: p.primaryText)),
                      )
                    : PageView.builder(
                        controller: _pages,
                        itemCount: prop.photos.length,
                        onPageChanged: (i) => setState(() => _page = i),
                        itemBuilder: (_, i) => NetImage(url: prop.photos[i], width: double.infinity, height: 260, radius: 0),
                      ),
              ),
              PositionedDirectional(
                top: MediaQuery.of(context).padding.top + 8,
                start: 12,
                child: CircleIconBtn(
                  icon: Icons.arrow_back_rounded,
                  size: 42,
                  iconSize: 20,
                  background: Colors.white.withValues(alpha: 0.92),
                  foreground: Colors.black87,
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onPressed: () => context.canPop() ? context.pop() : context.go(LandlordRoutes.properties),
                ),
              ),
              PositionedDirectional(
                top: MediaQuery.of(context).padding.top + 8,
                end: 12,
                child: CircleIconBtn(
                  icon: Icons.edit_outlined,
                  size: 42,
                  iconSize: 20,
                  background: Colors.white.withValues(alpha: 0.92),
                  foreground: Colors.black87,
                  tooltip: l.landlordEditProperty,
                  onPressed: () => context.push(LandlordRoutes.editProperty(prop.id)),
                ),
              ),
              if (prop.photos.length > 1)
                Positioned(
                  bottom: 16,
                  left: 0,
                  right: 0,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < prop.photos.length; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: i == _page ? 18 : 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: i == _page ? Colors.white : Colors.white70,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
          Transform.translate(
            offset: const Offset(0, -20),
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
              decoration: BoxDecoration(
                color: p.background,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HiddenListingMark(listing: prop, padding: const EdgeInsets.only(bottom: 8)),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: UserText(prop.title,
                            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: p.textPrimary)),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: (full ? AppColors.rose600 : AppColors.emerald600).withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(prop.availability.localized(l),
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: full ? AppColors.rose600 : AppColors.emerald700)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(Icons.location_on_outlined, size: 16, color: p.textMuted),
                      const SizedBox(width: 4),
                      Expanded(
                        child: UserText(prop.address,
                            maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.textSecondary)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('${formatEgp(prop.monthlyRent)} ${t('/ month', '/ شهر')}',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.primaryText)),
                  const SizedBox(height: 18),
                  Text(t('Summary', 'الملخص'),
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.textPrimary)),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      tile(Icons.visibility_outlined, '${prop.views}', l.landlordStatPropertyViews),
                      const SizedBox(width: 12),
                      tile(Icons.favorite_border_rounded, '${prop.favoritesCount}', l.landlordStatTotalFavorites,
                          tint: AppColors.rose600),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      tile(Icons.bed_outlined, '${prop.availableBeds}', t('Free beds', 'أسرّة متاحة'),
                          tint: AppColors.emerald600),
                      const SizedBox(width: 12),
                      tile(Icons.assignment_outlined, '$waiting', l.landlordStatPendingRequests,
                          tint: AppColors.amber600),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlineBrandButton(
                          label: full ? t('Mark as available', 'اجعله متاحًا') : t('Mark as full', 'اجعله مكتملًا'),
                          onPressed: _busy ? null : _toggleAvailability,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: PrimaryButton(
                          label: t('Analytics', 'الإحصائيات'),
                          icon: Icons.insights_outlined,
                          fontSize: 14,
                          onPressed: () => context.push(LandlordRoutes.analyticsOf(prop.id)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: Text(t('Requests for this listing', 'طلبات هذا العقار'),
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.textPrimary)),
                      ),
                      Text('${requests.length}', style: TextStyle(color: p.textMuted, fontWeight: FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (requests.isEmpty)
                    SurfaceCard(
                      shadow: false,
                      padding: const EdgeInsets.all(18),
                      child: Text(
                        t('No requests yet. Visit and move-in requests for this listing will show up here.',
                            'مفيش طلبات لسه. طلبات المعاينة والحجز لهذا العقار هتظهر هنا.'),
                        style: TextStyle(color: p.textSecondary),
                      ),
                    )
                  else
                    SurfaceCard(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        children: [
                          for (final (i, b) in requests.take(8).indexed) ...[
                            if (i > 0) Divider(height: 1, color: p.border),
                            InkWell(
                              onTap: () => context.push(LandlordRoutes.student(b.studentId)),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                child: Row(
                                  children: [
                                    InitialsAvatar(name: b.studentName, size: 42),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          UserText(b.studentName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                  fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                                          Text(
                                            b.isVisit
                                                ? t('Visit · ${b.date}', 'معاينة · ${b.date}')
                                                : t('Move-in · ${b.date}', 'حجز · ${b.date}'),
                                            style: TextStyle(fontSize: 12, color: p.textSecondary),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(b.status.localized(l),
                                        style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: switch (b.status) {
                                              BookingStatus.pending => AppColors.amber600,
                                              BookingStatus.accepted => AppColors.emerald600,
                                              _ => AppColors.rose600,
                                            })),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  if (requests.isNotEmpty)
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton(
                        onPressed: () => context.go(LandlordRoutes.requests),
                        child: Text(t('Open all requests', 'فتح كل الطلبات')),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
