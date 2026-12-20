import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../state/student_state.dart';
import 'motion.dart';

AvailabilityBadge availabilityBadge(BuildContext context, AvailabilityStatus s) =>
    AvailabilityBadge(status: s, label: s.localized(context.l10n));

/// The badge of a listing's availability. A fully booked listing that names a later day it is free
/// from says so instead ("From Sep 1, 2027"), because that is what a student planning ahead needs.
Widget availabilityBadgeFor(BuildContext context, Property property) {
  final from = property.availableFrom;
  final now = DateTime.now();
  final today = isoDate(DateTime(now.year, now.month, now.day));
  if (property.availability == AvailabilityStatus.fullyBooked && from != null && from.compareTo(today) > 0) {
    final p = context.palette;
    return Pill(
      label: context.l10n.badgeAvailableFrom(isoDateText(context.l10n, from)),
      icon: Icons.event_available_outlined,
      background: p.chip,
      foreground: p.textBody,
    );
  }
  return availabilityBadge(context, property.availability);
}

/// A listing's availability, or that it is not available right now when it is hidden from students.
Widget listingStatusBadge(BuildContext context, Property property) {
  if (!property.hiddenFromStudents) return availabilityBadgeFor(context, property);
  final p = context.palette;
  return Pill(
    label: context.l10n.listingNotAvailableNow,
    icon: Icons.visibility_off_outlined,
    background: p.chip,
    foreground: p.textBody,
  );
}

/// The "Inspected" badge of a listing an administrator marked, with the day.
Widget inspectedBadge(BuildContext context, Inspection mark) =>
    InspectedBadge(label: inspectedText(context.l10n, mark));

/// The badge of a listing whose landlord's approval holds ([Property.landlordVerified]), readable
/// on a photo too.
Widget verifiedLandlordBadge(BuildContext context) => Pill(
      label: context.l10n.badgeVerifiedLandlord,
      icon: Icons.verified_user_rounded,
      background: AppColors.primary,
      foreground: Colors.white,
      fontSize: 12,
    );

/// The badges a card carries for [property], or null when it has none.
Widget? trustBadges(BuildContext context, Property property) {
  final badges = [
    if (property.landlordVerified) verifiedLandlordBadge(context),
    if (property.inspection case final mark?) inspectedBadge(context, mark),
  ];
  return badges.isEmpty ? null : Wrap(spacing: 6, runSpacing: 4, children: badges);
}

String? _photoTag(PhotoPlace? place, Property property) =>
    place == null ? null : listingPhotoTag(place, property.id);

/// Opens [property] from a card in [place], whose photo then moves to the details page.
void _openFrom(BuildContext context, PhotoPlace? place, Property property) {
  final tag = _photoTag(place, property);
  openProperty(context, property.id, from: tag == null ? null : ListingOpening(preview: property, photoTag: tag));
}

/// Round white heart button that sits on top of photos.
class HeartOverlayButton extends StatelessWidget {
  const HeartOverlayButton({super.key, required this.propertyId, this.size = 32, this.onToggle});
  final String propertyId;
  final double size;

  /// Called on a tap, before the listing is saved or unsaved.
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final fav = isFavorite(context, propertyId);
    return HeartPop(
      saved: fav,
      child: CircleIconBtn(
        icon: fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        foreground: fav ? AppColors.rose500 : (context.isDark ? AppColors.slate300 : AppColors.slate600),
        background: context.isDark ? AppColors.slate900.withValues(alpha: 0.8) : Colors.white.withValues(alpha: 0.9),
        size: size,
        iconSize: 16,
        shadow: true,
        tooltip: fav ? context.l10n.commonRemoveFromSaved : context.l10n.commonSave,
        onPressed: () {
          onToggle?.call();
          toggleFavorite(context, propertyId);
        },
      ),
    );
  }
}

/// Inline heart (no background) for list rows.
class HeartInline extends StatelessWidget {
  const HeartInline({super.key, required this.propertyId, this.onToggle});
  final String propertyId;

  /// Called on a tap, before the listing is saved or unsaved.
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final fav = isFavorite(context, propertyId);
    return Semantics(
      container: true,
      button: true,
      child: Tooltip(
        message: fav ? context.l10n.commonRemoveFromSaved : context.l10n.commonSave,
        child: InkResponse(
          onTap: () {
            onToggle?.call();
            toggleFavorite(context, propertyId);
          },
          radius: 22,
          child: MinTapTarget(
            child: HeartPop(
              saved: fav,
              child: Icon(
                fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                size: 18,
                color: fav ? AppColors.rose500 : context.palette.textMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 220-wide card in the Featured carousel.
class FeaturedPropertyCard extends StatelessWidget {
  const FeaturedPropertyCard({super.key, required this.property, this.photoPlace});
  final Property property;

  /// Where the card is shown, for the photo to move to the details page. None: it stays.
  final PhotoPlace? photoPlace;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      width: 220,
      child: SurfaceCard(
        padding: EdgeInsets.zero,
        onTap: () => _openFrom(context, photoPlace, property),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 128,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ListingHero(tag: _photoTag(photoPlace, property), child: NetImage(url: property.coverPhoto)),
                  if (property.featured)
                    PositionedDirectional(
                      top: 10,
                      start: 10,
                      child: Pill(
                        label: context.l10n.badgeFeatured,
                        background: AppColors.primary,
                        foreground: Colors.white,
                        fontSize: 12,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                      ),
                    ),
                  PositionedDirectional(top: 0, end: 0, child: HeartOverlayButton(propertyId: property.id)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  UserText(property.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                  const SizedBox(height: 2),
                  UserText(property.address,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: p.textSecondary)),
                  if (trustBadges(context, property) case final badges?)
                    Padding(padding: const EdgeInsets.only(top: 6), child: badges),
                  const SizedBox(height: 6),
                  PriceText(rent: property.monthlyRent, suffix: context.l10n.commonPerMonth, wrap: true),
                  const SizedBox(height: 8),
                  _Spread(
                    start: availabilityBadgeFor(context, property),
                    end: RatingLabel(rating: property.rating, newLabel: context.l10n.commonNew),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small card with a photo, the title and the rent (Continue looking).
class CompactPropertyCard extends StatelessWidget {
  const CompactPropertyCard({super.key, required this.property, this.photoPlace});
  final Property property;

  /// Where the card is shown, for the photo to move to the details page. None: it stays.
  final PhotoPlace? photoPlace;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      width: 150,
      child: SurfaceCard(
        padding: EdgeInsets.zero,
        onTap: () => _openFrom(context, photoPlace, property),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListingHero(
              tag: _photoTag(photoPlace, property),
              child: NetImage(url: property.coverPhoto, height: 90, width: double.infinity),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  UserText(property.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                  const SizedBox(height: 4),
                  PriceText(rent: property.monthlyRent, fontSize: 14),
                  if (trustBadges(context, property) case final badges?)
                    Padding(padding: const EdgeInsets.only(top: 4), child: badges),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// `EGP 3,800 /mo` with the suffix in small grey.
class PriceText extends StatelessWidget {
  const PriceText({
    super.key,
    required this.rent,
    this.suffix,
    this.fontSize = 14,
    this.color,
    this.suffixSize,
    this.wrap = false,
  });
  final int rent;

  /// Text after the price. Defaults to the short period word (`/mo`).
  final String? suffix;
  final double fontSize;
  final Color? color;
  final double? suffixSize;

  /// Continues on another line, instead of being cut short, where one is not enough.
  final bool wrap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final period = suffix ?? context.l10n.commonPerMonthShort;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: formatEgp(rent),
            style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w800, color: color ?? p.textPrimary),
          ),
          TextSpan(
            text: period.startsWith('/') && period.length <= 3 ? period : ' $period',
            style: TextStyle(fontSize: suffixSize ?? 12, fontWeight: FontWeight.w400, color: p.textMuted),
          ),
        ],
      ),
      maxLines: wrap ? null : 1,
      overflow: wrap ? null : TextOverflow.ellipsis,
    );
  }
}

/// [start] and [end] at the two edges of a line; [end] moves to a line of its own where both do not
/// fit, as with large text.
class _Spread extends StatelessWidget {
  const _Spread({required this.start, required this.end});

  final Widget start;
  final Widget end;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [start, end],
        ),
      );
}

/// Horizontal row card: 96px photo + details (Nearest to Campus / Saved). As tall as the photo, and
/// taller where large text needs it.
class PropertyRowCard extends StatelessWidget {
  const PropertyRowCard(
      {super.key,
      required this.property,
      this.trailingBottom,
      this.showDistance = true,
      this.photoPlace,
      this.distanceFrom});

  final Property property;

  /// The campus the distance is shown from; null for the listing's own.
  final String? distanceFrom;

  /// Where the card is shown, for the photo to move to the details page. None: it stays.
  final PhotoPlace? photoPlace;

  /// Replaces the type label on the bottom row (e.g. "+ Compare").
  final Widget? trailingBottom;
  final bool showDistance;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SurfaceCard(
      padding: const EdgeInsets.all(10),
      onTap: () => _openFrom(context, photoPlace, property),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListingHero(
            tag: _photoTag(photoPlace, property),
            child: NetImage(url: property.coverPhoto, width: 96, height: 96, radius: 12),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 96),
              // With room to spare, the three parts spread over the photo's height.
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            UserText(property.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                            UserText(property.address,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, color: p.textSecondary)),
                            if (trustBadges(context, property) case final badges?)
                              Padding(padding: const EdgeInsets.only(top: 4), child: badges),
                          ],
                        ),
                      ),
                      HeartInline(propertyId: property.id),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: _Spread(
                      start: PriceText(rent: property.monthlyRent, wrap: true),
                      end: showDistance
                          ? Text(listingDistanceText(context.l10n, property, campus: distanceFrom),
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.textSecondary))
                          : const SizedBox.shrink(),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: _Spread(
                      start: listingStatusBadge(context, property),
                      end: trailingBottom ??
                          Text(property.type.localized(context.l10n),
                              style: TextStyle(fontSize: 12, color: p.textSecondary)),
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

/// Large search-result card with 160px photo.
class PropertyLargeCard extends StatelessWidget {
  const PropertyLargeCard({super.key, required this.property, this.photoPlace, this.distanceFrom});
  final Property property;

  /// The campus the distance is shown from; null for the listing's own.
  final String? distanceFrom;

  /// Where the card is shown, for the photo to move to the details page. None: it stays.
  final PhotoPlace? photoPlace;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SurfaceCard(
      padding: EdgeInsets.zero,
      onTap: () => _openFrom(context, photoPlace, property),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 160,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ListingHero(tag: _photoTag(photoPlace, property), child: NetImage(url: property.coverPhoto)),
                PositionedDirectional(
                  top: 10,
                  start: 10,
                  // Leaves room for the heart.
                  end: 56,
                  child: Align(
                    alignment: AlignmentDirectional.topStart,
                    child: Pill(
                    label: context.l10n.cardTypeGender(
                        property.type.localized(context.l10n), property.gender.localized(context.l10n)),
                    background: Colors.black.withValues(alpha: 0.6),
                    foreground: Colors.white,
                    fontSize: 12,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  ),
                  ),
                ),
                PositionedDirectional(top: 2, end: 2, child: HeartOverlayButton(propertyId: property.id)),
                if (trustBadges(context, property) case final badges?)
                  PositionedDirectional(
                    bottom: 10,
                    start: 10,
                    end: 10,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: badges,
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          UserText(property.title,
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Icon(Icons.location_on_outlined, size: 12, color: p.primaryText),
                              const SizedBox(width: 4),
                              Expanded(
                                child: UserText(
                                  property.address,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 14, color: p.textSecondary),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            listingDistanceText(context.l10n, property, campus: distanceFrom),
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    RatingLabel(rating: property.rating, newLabel: context.l10n.commonNew, boxed: true),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: PriceText(
                        wrap: true,
                        rent: property.monthlyRent,
                        suffix: context.l10n.commonPerMonth,
                        fontSize: 16,
                        suffixSize: 14,
                        color: p.primaryText,
                      ),
                    ),
                    availabilityBadgeFor(context, property),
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
