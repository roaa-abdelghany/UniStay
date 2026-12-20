import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';
import 'package:url_launcher/url_launcher.dart';

import '../state/student_state.dart';
import '../widgets/browsable_listings.dart';
import '../widgets/contact_choices.dart';
import '../widgets/listing_location.dart';
import '../widgets/listing_trust.dart';
import '../widgets/motion.dart';
import '../widgets/property_cards.dart';

class PropertyDetailsScreen extends StatefulWidget {
  const PropertyDetailsScreen({super.key, required this.propertyId, this.opening});
  final String propertyId;

  /// Set when a card opened the page.
  final ListingOpening? opening;

  @override
  State<PropertyDetailsScreen> createState() => _PropertyDetailsScreenState();
}

class _PropertyDetailsScreenState extends State<PropertyDetailsScreen> {
  final _pages = PageController();
  int _photo = 0;
  late Stream<Property?> _listing = context.services.properties.watchById(widget.propertyId);

  void _retry() => setState(() {
        _listing = context.services.properties.watchById(widget.propertyId);
      });

  /// Kept from the first build: the photo's way back needs the same tag.
  late final ListingOpening? _opening = widget.opening;

  /// The landlord's phone number while this student may read it (after an accepted visit), else null.
  late final Stream<String?> _phone = _watchPhone();

  Stream<String?> _watchPhone() {
    final me = context.read<SessionCubit>().state.profile;
    if (me == null) return Stream.value(null);
    return context.services.properties.watchContactPhone(widget.propertyId, me.id);
  }

  /// Opens the system share sheet with the listing's details (and its link when [shareBaseUrl] is set).
  /// Falls back to copying the text when sharing is unavailable.
  Future<void> _share(BuildContext context, Property prop) async {
    final l = context.l10n;
    var text = l.detailShareText(prop.title, formatEgp(prop.monthlyRent), prop.address);
    final base = shareBaseUrl.replaceAll(RegExp(r'/+$'), '');
    if (base.isNotEmpty) text = '$text\n$base/property/${prop.id}';
    try {
      await SharePlus.instance.share(ShareParams(text: text, title: prop.title));
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: text));
      if (context.mounted) showToast(context, l.detailShareCopied);
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _goPhoto(int i, int count) {
    final next = (i + count) % count;
    if (reduceMotionOf(context)) {
      _pages.jumpToPage(next);
    } else {
      _pages.animateToPage(next, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  /// Landlord-supplied links are only opened when they are plain http(s) URLs.
  static Uri? _webUri(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || !uri.hasAuthority || (uri.scheme != 'http' && uri.scheme != 'https')) return null;
    return uri;
  }

  Future<void> _openVideo(Uri uri) async {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication).catchError((_) => false);
    if (!ok && mounted) showToast(context, context.l10n.detailVideoFailed, ToastType.error);
  }

  Future<void> _call(String number) async {
    final phone = number.replaceAll(RegExp(r'[^0-9+]'), '');
    if (phone.isEmpty) {
      showToast(context, context.l10n.detailNoPhone, ToastType.info);
      return;
    }
    final ok = await launchUrl(Uri(scheme: 'tel', path: phone)).catchError((_) => false);
    if (!ok && mounted) showToast(context, context.l10n.detailCallNumber(number), ToastType.info);
  }

  void _message(Property prop) {
    final me = context.read<SessionCubit>().state.profile;
    if (me == null) return;
    if (prop.landlordId == me.id) return;
    context.push(
      SharedRoutes.chat,
      extra: ChatArgs(
        threadId: ChatMessage.threadIdFor(prop.id, me.id, prop.landlordId),
        propertyId: prop.id,
        propertyTitle: prop.title,
        peerId: prop.landlordId,
        peerName: prop.landlordName,
      ),
    );
  }

  void _report(Property prop) {
    var reason = Catalog.reportReasons.first;
    var busy = false;
    showModalCard<void>(
      context,
      title: context.l10n.reportTitle,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, setSheet) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            UniDropdown<String>(
              value: reason,
              items: Catalog.reportReasons,
              labelOf: (r) => reportReasonLabel(context.l10n, r),
              fontSize: 14,
              onChanged: (r) => setSheet(() => reason = r),
            ),
            const SizedBox(height: 16),
            PrimaryButton(
              label: context.l10n.reportSubmit,
              color: AppColors.rose600,
              height: 46,
              fontSize: 14,
              loading: busy,
              onPressed: () async {
                if (busy) return;
                final me = context.read<SessionCubit>().state.profile;
                if (me == null) return;
                if (reason.trim().isEmpty || reason.length > 200) {
                  showToast(context, context.l10n.reportChooseReason, ToastType.error);
                  return;
                }
                setSheet(() => busy = true);
                try {
                  await context.services.actions.reportListing(me, prop, reason);
                  if (sheet.mounted) Navigator.of(sheet).pop();
                  if (mounted) {
                    showToast(context, context.l10n.reportSubmitted, ToastType.info);
                  }
                } on AppFailure catch (e) {
                  if (sheet.mounted) setSheet(() => busy = false);
                  if (mounted) showToast(context, failureText(context.l10n, e), ToastType.error);
                } catch (_) {
                  if (sheet.mounted) setSheet(() => busy = false);
                  if (mounted) showToast(context, context.l10n.reportSubmitFailed, ToastType.error);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Property?>(
      stream: _listing,
      // The card's copy is on the first frame, where the moving photo lands.
      initialData: _opening?.preview,
      builder: (context, snap) {
        final prop = snap.data;
        if (prop == null) {
          return Scaffold(
            appBar: SubHeader(title: context.l10n.detailTitle),
            body: snap.connectionState == ConnectionState.waiting
                ? LoadingState(label: context.l10n.commonLoadingDots)
                : snap.hasError
                ? PageState(
                    child: ErrorState(
                      title: context.l10n.listingLoadFailed,
                      retryLabel: context.l10n.commonRetry,
                      onRetry: _retry,
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.all(16),
                    child: EmptyState(icon: Icons.home_work_outlined, title: context.l10n.listingNoLongerAvailable),
                  ),
          );
        }
        // Above the scrolling list, so the number is followed however far the page is scrolled.
        return StreamBuilder<String?>(
          stream: _phone,
          builder: (context, phone) => _details(context, prop, phone),
        );
      },
    );
  }

  Widget _details(BuildContext context, Property prop, AsyncSnapshot<String?> phoneSnapshot) {
    final phone = phoneSnapshot.data;
    final phoneKnown = phoneSnapshot.connectionState != ConnectionState.waiting;
    final p = context.palette;
    final fav = isFavorite(context, prop.id);
    final videoUri = _webUri(prop.videoUrl);
    // A listing without photos shows the app's own placeholder, which loads nothing.
    final photos = prop.photos.isEmpty ? const [''] : prop.photos;
    final shownAmenities = Catalog.amenities.where((a) => prop.amenities.contains(a.id)).toList();
    final me = context.watch<SessionCubit>().state.profile;
    // A blocked landlord can be neither booked, messaged nor called from here, and neither can the
    // landlord of a listing hidden from students.
    final block = blockOnLandlord(context, prop);
    final reachable = block == null && !prop.hiddenFromStudents;
    final canBlock = block == null && me != null && prop.landlordId.isNotEmpty && prop.landlordId != me.id;
    final homeCampus = campusOf(me);
    final otherCampusKm =
        homeCampus == null || homeCampus == prop.university ? null : prop.distanceTo(homeCampus);

    Widget heading(String t) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(t, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
        );

    return Scaffold(
      backgroundColor: p.surface,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          // ---- Media gallery ----
          SizedBox(
            height: 256 + MediaQuery.of(context).padding.top,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(
                  color: AppColors.slate900,
                  child: PageView.builder(
                    controller: _pages,
                    itemCount: photos.length,
                    onPageChanged: (i) => setState(() => _photo = i),
                    itemBuilder: (_, i) => i == 0
                        ? ListingHero(tag: _opening?.photoTag, child: NetImage(url: photos[i]))
                        : NetImage(url: photos[i]),
                  ),
                ),
                Positioned(
                  top: MediaQuery.of(context).padding.top + 16,
                  left: 10,
                  right: 10,
                  child: Row(
                    children: [
                      CircleIconBtn(
                        // The chevrons on this screen mirror themselves in right-to-left layouts.
                        icon: Icons.chevron_left_rounded,
                        size: 36,
                        background: p.surface.withValues(alpha: 0.9),
                        shadow: true,
                        tooltip: context.l10n.commonBack,
                        onPressed: () => context.canPop() ? context.pop() : context.go(StudentRoutes.home),
                      ),
                      Expanded(
                        child: videoUri == null
                            ? const SizedBox.shrink()
                            : Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: TapArea(
                                  borderRadius: BorderRadius.circular(999),
                                  onTap: () => _openVideo(videoUri),
                                  child: Material(
                                    color: p.surface.withValues(alpha: 0.9),
                                    borderRadius: BorderRadius.circular(999),
                                    elevation: 1,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.videocam_outlined, size: 16, color: p.primaryText),
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: Text(context.l10n.detailVideo,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.w700,
                                                    color: p.primaryText)),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                      ),
                      CircleIconBtn(
                        icon: Icons.share_outlined,
                        size: 36,
                        iconSize: 16,
                        background: p.surface.withValues(alpha: 0.9),
                        shadow: true,
                        tooltip: context.l10n.commonShare,
                        onPressed: () => _share(context, prop),
                      ),
                      HeartPop(
                        saved: fav,
                        child: CircleIconBtn(
                          icon: fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                          size: 36,
                          iconSize: 16,
                          foreground: fav ? AppColors.rose500 : p.textPrimary,
                          background: p.surface.withValues(alpha: 0.9),
                          shadow: true,
                          tooltip: fav ? context.l10n.commonRemoveFromSaved : context.l10n.commonSave,
                          onPressed: () => toggleFavorite(context, prop.id),
                        ),
                      ),
                    ],
                  ),
                ),
                if (photos.length > 1) ...[
                  PositionedDirectional(
                    start: 4,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: CircleIconBtn(
                        icon: Icons.chevron_left_rounded,
                        size: 32,
                        iconSize: 18,
                        background: Colors.black.withValues(alpha: 0.4),
                        foreground: Colors.white,
                        tooltip: context.l10n.detailPrevPhoto,
                        onPressed: () => _goPhoto(_photo - 1, photos.length),
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    end: 4,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: CircleIconBtn(
                        icon: Icons.chevron_right_rounded,
                        size: 32,
                        iconSize: 18,
                        background: Colors.black.withValues(alpha: 0.4),
                        foreground: Colors.white,
                        tooltip: context.l10n.detailNextPhoto,
                        onPressed: () => _goPhoto(_photo + 1, photos.length),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 12,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Pill(
                        label: '${_photo + 1}/${photos.length}',
                        background: Colors.black.withValues(alpha: 0.6),
                        foreground: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          // ---- Content ----
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: UserText(prop.title,
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: p.textPrimary)),
                    ),
                    IconButton(
                      tooltip: context.l10n.reportTooltip,
                      onPressed: () => _report(prop),
                      icon: Icon(Icons.outlined_flag_rounded, size: 18, color: p.textSecondary),
                    ),
                    if (canBlock)
                      PopupMenuButton<void>(
                        icon: Icon(Icons.more_vert_rounded, size: 18, color: p.textSecondary),
                        itemBuilder: (_) => [
                          PopupMenuItem<void>(
                            onTap: () =>
                                confirmBlock(context, userId: prop.landlordId, name: prop.landlordName),
                            child: Text(context.l10n.detailBlockLandlord),
                          ),
                        ],
                      ),
                  ],
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Icon(Icons.location_on_outlined, size: 14, color: p.primaryText),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.l10n.detailLocationLine(context.inSentence(prop.address), formatKm(prop.distanceKm),
                                universityLabel(context.l10n, prop.university)),
                            style: TextStyle(fontSize: 14, color: p.textSecondary),
                          ),
                          if (walkingTimeText(context.l10n, prop.distanceKm) case final walk?)
                            Text(walk, style: TextStyle(fontSize: 14, color: p.textSecondary)),
                          // From the student's own campus too, when the listing is another's.
                          if (otherCampusKm != null)
                            Text(distanceText(context.l10n, otherCampusKm, from: homeCampus),
                                style: TextStyle(fontSize: 14, color: p.textSecondary)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // The badge goes under the price where the two do not fit side by side.
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    PriceText(
                      rent: prop.monthlyRent,
                      suffix: context.l10n.commonPerMonth,
                      fontSize: 20,
                      suffixSize: 14,
                      wrap: true,
                    ),
                    listingStatusBadge(context, prop),
                    if (prop.inspection case final mark?) inspectedBadge(context, mark),
                  ],
                ),
                if (prop.inspection case final mark? when mark.note.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(context.l10n.detailInspectionNote(context.inSentence(mark.note)),
                        style: TextStyle(fontSize: 14, color: p.textBody)),
                  ),
                const SizedBox(height: 4),
                Text.rich(
                  TextSpan(
                    style: TextStyle(fontSize: 14, color: p.textSecondary),
                    children: [
                      TextSpan(text: context.l10n.detailDeposit),
                      TextSpan(
                        text: formatEgp(prop.deposit),
                        style: TextStyle(fontWeight: FontWeight.w700, color: p.textBody),
                      ),
                      if (prop.additionalCosts.trim().isNotEmpty) TextSpan(text: ' • ${context.inSentence(prop.additionalCosts)}'),
                    ],
                  ),
                ),
                PriceGuideCard(property: prop),
                const SizedBox(height: 20),
                // Every amenity, wrapping onto as many lines as they take.
                if (shownAmenities.isNotEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      border: Border.symmetric(horizontal: BorderSide(color: p.border)),
                    ),
                    child: LayoutBuilder(
                      builder: (context, box) {
                        // Fewer to a line where large text needs the width.
                        final wanted = MediaQuery.textScalerOf(context).scale(64);
                        final columns = (box.maxWidth / wanted).floor().clamp(2, 8);
                        return Wrap(
                          runSpacing: 12,
                          children: [
                            for (final a in shownAmenities)
                              SizedBox(
                                width: (box.maxWidth / columns).floorToDouble(),
                                child: Column(
                                  children: [
                                    Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(color: p.primarySoft, shape: BoxShape.circle),
                                      child: Icon(AmenityIcons.of(a.id), size: 20, color: p.primaryText),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(amenityLabel(context.l10n, a.id, short: true),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                            fontSize: 12, fontWeight: FontWeight.w600, color: p.textBody)),
                                  ],
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 20),
                _InfoPair(
                  _InfoBox(
                      icon: Icons.apartment_rounded,
                      label: context.l10n.commonType,
                      value: prop.type.localized(context.l10n)),
                  _InfoBox(
                      icon: Icons.people_outline_rounded,
                      label: context.l10n.commonGender,
                      value: prop.gender.localized(context.l10n)),
                ),
                const SizedBox(height: 10),
                _InfoPair(
                  _InfoBox(
                      icon: Icons.bed_outlined,
                      label: context.l10n.detailAvailableBeds,
                      value: context.l10n.detailBedsCount(prop.availableBeds)),
                  _InfoBox(
                      icon: Icons.meeting_room_outlined,
                      label: context.l10n.detailRooms,
                      value: context.l10n.detailRoomsCount(prop.rooms)),
                ),
                if (prop.availableFrom case final day?) ...[
                  const SizedBox(height: 10),
                  _InfoPair(
                    _InfoBox(
                        icon: Icons.event_available_outlined,
                        label: context.l10n.detailAvailableFrom,
                        value: isoDateText(context.l10n, day)),
                    const SizedBox.shrink(),
                  ),
                ],
                const SizedBox(height: 20),
                heading(context.l10n.propertyAbout),
                UserText(prop.description, style: TextStyle(fontSize: 14, height: 1.6, color: p.textBody)),
                const SizedBox(height: 20),
                if (prop.rules.isNotEmpty) ...[
                  heading(context.l10n.detailRules),
                  for (final rule in prop.rules)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Icon(Icons.check_circle_outline_rounded, size: 14, color: p.primaryText),
                          const SizedBox(width: 8),
                          Expanded(child: UserText(rule, style: TextStyle(fontSize: 14, color: p.textBody))),
                        ],
                      ),
                    ),
                  const SizedBox(height: 14),
                ],
                if (prop.nearbyServices.isNotEmpty) ...[
                  heading(context.l10n.detailNearby),
                  for (final s in prop.nearbyServices)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: p.surfaceMuted, borderRadius: BorderRadius.circular(12)),
                      child: Row(
                        children: [
                          Icon(AmenityIcons.service(s.type), size: 16, color: AmenityIcons.serviceColor(s.type)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: UserText(s.name,
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: p.textPrimary)),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: UserText(s.distance,
                                textAlign: TextAlign.end,
                                style: TextStyle(
                                    fontSize: 14, fontWeight: FontWeight.w600, color: p.textSecondary)),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                ],
                ListingLocationSection(property: prop),
                const SizedBox(height: 20),
                heading(context.l10n.detailLandlordHeading),
                // Landlord card.
                Container(
                  key: const Key('landlord-card'),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: p.surfaceMuted,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: p.border),
                  ),
                  child: Column(
                    children: [
                      Row(
                    children: [
                      InitialsAvatar(
                          name: prop.landlordName,
                          url: prop.landlordAvatarUrl,
                          size: 44,
                          background: AppColors.primary,
                          foreground: Colors.white),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            UserText(prop.landlordName,
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                            Text(context.l10n.detailPropertyLandlord,
                                style: TextStyle(fontSize: 12, color: p.textSecondary)),
                            if (prop.landlordVerified)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: verifiedLandlordBadge(context),
                              ),
                            ReplyTimeLine(landlordId: prop.landlordId),
                          ],
                        ),
                      ),
                    ],
                      ),
                      if (reachable && prop.landlordId != me?.id) ...[
                        const SizedBox(height: 12),
                        ContactChoices(
                          property: prop,
                          phone: phone,
                          phoneKnown: phoneKnown,
                          onChat: () => _message(prop),
                          onCall: _call,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // Reviews link.
                Material(
                  color: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: p.borderStrong),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => context.push(StudentRoutes.reviews(prop.id)),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          const Icon(Icons.star_rounded, size: 22, color: AppColors.amber400),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    prop.rating > 0
                                        ? context.l10n.detailRatingLine(formatRating(prop.rating), prop.reviewCount)
                                        : context.l10n.detailNewNoReviews,
                                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                                Text(context.l10n.detailReadFeedback,
                                    style: TextStyle(fontSize: 14, color: p.textSecondary)),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded, color: p.textSecondary),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(color: p.surface, border: Border(top: BorderSide(color: p.border))),
        padding: const EdgeInsets.all(16),
        child: SafeArea(
          top: false,
          child: block != null
              ? BlockedLandlordNotice(block: block, screen: context)
              : prop.hiddenFromStudents
              ? const NotAvailableNotice()
              : Row(
                  children: [
                    Expanded(
                      child: OutlineBrandButton(
                        label: context.l10n.propertyBookVisit,
                        borderWidth: 2,
                        height: 48,
                        fontSize: 14,
                        onPressed: prop.availability == AvailabilityStatus.fullyBooked
                            ? null
                            : () => context.push(StudentRoutes.booking(prop.id)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: PrimaryButton(
                        label: context.l10n.propertyMessage,
                        height: 48,
                        fontSize: 14,
                        onPressed: () => _message(prop),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Two facts side by side, as tall as the taller one.
class _InfoPair extends StatelessWidget {
  const _InfoPair(this.first, this.second);

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [Expanded(child: first), const SizedBox(width: 10), Expanded(child: second)],
        ),
      );
}

class _InfoBox extends StatelessWidget {
  const _InfoBox({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // Read out together: "Beds free now, 2 Beds".
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: p.surfaceMuted, borderRadius: BorderRadius.circular(12)),
        child: Column(
          children: [
            Icon(icon, size: 18, color: p.primaryText),
            const SizedBox(height: 4),
            Text(label,
                textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: p.textSecondary)),
            const SizedBox(height: 2),
            Text(value,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
          ],
        ),
      ),
    );
  }
}
