import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import '../state/landlord_state.dart';
import '../widgets/hidden_listing_mark.dart';

/// Waits for the landlord's listings, then opens the form for [propertyId]
/// (or an empty form when `null`).
class PropertyFormRoute extends StatelessWidget {
  const PropertyFormRoute({super.key, this.propertyId});
  final String? propertyId;

  @override
  Widget build(BuildContext context) {
    if (propertyId == null) return const PropertyFormScreen();
    final live = context.watch<LandlordPropertiesCubit>().state;
    final prop = context.read<LandlordPropertiesCubit>().byId(propertyId!);
    if (prop != null) return PropertyFormScreen(key: ValueKey(prop.id), editing: prop);
    return Scaffold(
      appBar: SubHeader(title: context.l10n.landlordEditProperty),
      body: live.loading
          ? LoadingState(label: context.l10n.commonLoadingDots)
          // Not read is not the same as gone.
          : live.error != null
          ? PageState(
              child: ErrorState(
                title: context.l10n.landlordPropertiesLoadFailed,
                retryLabel: context.l10n.commonRetry,
                onRetry: context.read<LandlordPropertiesCubit>().retry,
              ),
            )
          : Padding(
              padding: const EdgeInsets.all(16),
              child: EmptyState(icon: Icons.apartment_rounded, title: context.l10n.landlordListingGone),
            ),
    );
  }
}

/// Only http and https links may be shown or opened (photos, tour video).
bool _isHttpUrl(String s) {
  final u = Uri.tryParse(s);
  return u != null && (u.scheme == 'http' || u.scheme == 'https') && u.host.isNotEmpty;
}

/// One nearby service being entered.
class _NearbyPlace {
  _NearbyPlace([this.stored])
      : type = stored?.type ?? NearbyServiceType.transport,
        name = TextEditingController(text: stored?.name ?? ''),
        distance = TextEditingController(text: stored?.distance ?? '');

  /// As the listing holds it, for a place that was there when the form opened.
  final NearbyService? stored;
  NearbyServiceType type;
  final TextEditingController name;
  final TextEditingController distance;

  bool get isEmpty => name.text.trim().isEmpty && distance.text.trim().isEmpty;

  /// A stored place nobody touched is written back as it is.
  bool get _untouched =>
      stored != null && type == stored!.type && name.text == stored!.name && distance.text == stored!.distance;

  bool get isIncomplete => !_untouched && (name.text.trim().isEmpty || distance.text.trim().isEmpty);

  NearbyService get service => _untouched
      ? stored!
      : NearbyService(name: name.text.trim(), type: type, distance: distance.text.trim());

  void dispose() {
    name.dispose();
    distance.dispose();
  }
}

class PropertyFormScreen extends StatefulWidget {
  const PropertyFormScreen({super.key, this.editing, this.tileProvider});
  final Property? editing;

  /// Overrides the map tiles; widget tests pass an in-memory provider so no network is used.
  final TileProvider? tileProvider;

  @override
  State<PropertyFormScreen> createState() => _PropertyFormScreenState();
}

class _PropertyFormScreenState extends State<PropertyFormScreen> {
  static const _maxPhotos = 10;

  Property? get _e => widget.editing;
  bool get _isEdit => _e != null;

  late final _title = TextEditingController(text: _e?.title ?? '');
  late final _address = TextEditingController(text: _e?.address ?? '');
  // A new listing starts with empty money fields and no invented rules or costs; the hints show examples.
  late final _rent = TextEditingController(text: '${_e?.monthlyRent ?? ''}');
  late final _deposit = TextEditingController(text: '${_e?.deposit ?? ''}');
  late final _rooms = TextEditingController(text: '${_e?.rooms ?? 2}');
  // What the bed count showed when the form opened. An accepted move-in may change the stored one
  // while the form is open, so an untouched field is not written back.
  late final String _openedBeds = '${_e?.availableBeds ?? 2}';
  late final _beds = TextEditingController(text: _openedBeds);
  // The first day a free bed can be taken; null when the listing does not say.
  late String? _availableFrom = _e?.availableFrom;
  final _photoUrl = TextEditingController();
  late final _videoUrl = TextEditingController(text: _e?.videoUrl ?? '');
  late final _costs = TextEditingController(text: _e?.additionalCosts ?? '');
  late final _rules = TextEditingController(text: (_e?.rules ?? const <String>[]).join(', '));
  late final _description = TextEditingController(text: _e?.description ?? '');

  late String _university = Catalog.selectableUniversities.contains(_e?.university)
      ? _e!.university
      : Catalog.defaultUniversity;
  late PropertyType _type = _e?.type ?? PropertyType.privateRoom;
  late GenderPref _gender = _e?.gender ?? GenderPref.any;
  // The pin on the map. Null until the landlord taps the map (legacy listings may have none).
  late double? _lat = _e?.lat;
  late double? _lng = _e?.lng;
  late List<String> _amenities = [...(_e?.amenities ?? const ['Wi-Fi', 'Air Conditioning', 'Furnished'])];
  late List<String> _photos = [...?_e?.photos];
  late final List<_NearbyPlace> _nearby = [
    for (final s in (_e?.nearbyServices ?? const <NearbyService>[]).take(NearbyService.maxPerListing))
      _NearbyPlace(s),
  ];
  bool _uploading = false;
  bool _saving = false;

  bool get _hasPin => _lat != null && _lng != null;

  /// The map opens on the chosen university's campus.
  ({double lat, double lng}) get _campus =>
      Catalog.locationOf(_university) ?? Catalog.locationOf(Catalog.defaultUniversity)!;

  /// Distance from the campus to the pin, computed by the domain. Before a pin is placed, a
  /// legacy listing keeps its stored distance and a new listing has none.
  double? get _distanceKm {
    if (!_hasPin) return _e?.distanceKm;
    return Property.distanceFor(_university, _lat, _lng) ?? _e?.distanceKm;
  }

  @override
  void dispose() {
    for (final c in [
      _title, _address, _rent, _deposit, _rooms, _beds, _photoUrl, _videoUrl, _costs, _rules, _description,
    ]) {
      c.dispose();
    }
    for (final place in _nearby) {
      place.dispose();
    }
    super.dispose();
  }

  void _removeNearby(_NearbyPlace place) {
    setState(() => _nearby.remove(place));
    // Its fields are still on screen until the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => place.dispose());
  }

  void _addPhotoUrl() {
    final url = _photoUrl.text.trim();
    if (!_isHttpUrl(url)) {
      showToast(context, context.l10n.landlordFormPhotoLink, ToastType.error);
      return;
    }
    if (_photos.length >= _maxPhotos) {
      showToast(context, context.l10n.landlordFormPhotoLimit(_maxPhotos), ToastType.error);
      return;
    }
    setState(() => _photos = [..._photos, url]);
    _photoUrl.clear();
  }

  Future<void> _pickPhotos() async {
    final me = context.read<SessionCubit>().state.profile;
    if (me == null) return;
    final room = _maxPhotos - _photos.length;
    if (room <= 0) {
      showToast(context, context.l10n.landlordFormPhotoLimit(_maxPhotos), ToastType.error);
      return;
    }
    try {
      final files = await ImagePicker().pickMultiImage(maxWidth: 1600, imageQuality: 85);
      if (files.isEmpty || !mounted) return;
      final picked = files.take(room).toList();
      setState(() => _uploading = true);
      for (final file in picked) {
        final bytes = await file.readAsBytes();
        if (!mounted) return;
        final url = await context.services.actions.uploadPhoto(me.id, bytes: bytes, fileName: file.name);
        if (!mounted) return;
        // Keep each photo as soon as it is stored, so a later failure does not lose it.
        setState(() => _photos = [..._photos, url]);
      }
      if (mounted) {
        final trimmed = files.length > room;
        showToast(
          context,
          trimmed
              ? context.l10n.landlordFormPhotosAdded('$room', '$_maxPhotos')
              : context.l10n.landlordFormPhotosUploaded,
          trimmed ? ToastType.info : ToastType.success,
        );
      }
    } on AppFailure catch (e) {
      if (mounted) showToast(context, failureText(context.l10n, e), ToastType.error);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.landlordFormPhotoUploadFailed, ToastType.error);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  /// The first problem with the form, or `null` when it can be saved.
  String? _problem() {
    if (_title.text.trim().isEmpty || _address.text.trim().isEmpty) {
      return context.l10n.landlordFormMissingFields;
    }
    final rent = int.tryParse(_rent.text.trim());
    if (rent == null || rent < 1 || rent > 1000000) {
      return context.l10n.landlordFormRentInvalid;
    }
    final deposit = int.tryParse(_deposit.text.trim());
    if (deposit == null || deposit < 0 || deposit > 1000000) {
      return context.l10n.landlordFormDepositInvalid;
    }
    // A new listing needs a pin, and so does moving an older one to another university: the rules
    // check the distance against both.
    if (!_hasPin && (!_isEdit || _university != _e!.university)) {
      return context.l10n.landlordFormPlacePin;
    }
    final video = _videoUrl.text.trim();
    if (video.isNotEmpty && !_isHttpUrl(video)) {
      return context.l10n.landlordFormVideoLink;
    }
    for (final place in _nearby.where((p) => !p.isEmpty)) {
      if (place.isIncomplete) return context.l10n.landlordFormNearbyIncomplete;
      if (!place.service.fitsRules) return context.l10n.landlordFormNearbyTooLong;
    }
    return null;
  }

  void _onMapTap(double lat, double lng) => setState(() {
        _lat = lat;
        _lng = lng;
      });

  Future<void> _save() async {
    final me = context.read<SessionCubit>().state.profile;
    if (me == null || _saving) return;
    final problem = _problem();
    if (problem != null) {
      showToast(context, problem, ToastType.error);
      return;
    }
    final rules = _rules.text.split(',').map((r) => r.trim()).where((r) => r.isNotEmpty).take(30).toList();
    final beds = (int.tryParse(_beds.text.trim()) ?? 0).clamp(0, 200).toInt();
    final video = _videoUrl.text.trim();
    final e = _e;
    final prop = Property(
      id: e?.id ?? '',
      title: _title.text.trim(),
      address: _address.text.trim(),
      area: _address.text.split(',').first.trim(),
      university: _university,
      distanceKm: _distanceKm ?? 0,
      monthlyRent: int.parse(_rent.text.trim()),
      deposit: int.parse(_deposit.text.trim()),
      additionalCosts: _costs.text.trim().isEmpty ? 'Utilities per agreement' : _costs.text.trim(),
      type: _type,
      gender: _gender,
      furnished: _amenities.contains('Furnished'),
      rooms: (int.tryParse(_rooms.text.trim()) ?? 1).clamp(1, 50).toInt(),
      availableBeds: beds,
      availableFrom: _availableFrom,
      // Pausing is done from the list, not here: an edit keeps it as it was.
      paused: _e?.paused ?? false,
      availability: Property.availabilityAfterEdit(
        beds: beds,
        previousBeds: e?.availableBeds,
        current: e?.availability ?? AvailabilityStatus.available,
      ),
      featured: e?.featured ?? false,
      rating: e?.rating ?? 0,
      reviewCount: e?.reviewCount ?? 0,
      views: e?.views ?? 0,
      favoritesCount: e?.favoritesCount ?? 0,
      description: _description.text.trim().isEmpty
          ? 'Clean, well-maintained student housing near university campus.'
          : _description.text.trim(),
      rules: rules,
      amenities: _amenities,
      photos: _photos,
      videoUrl: video.isEmpty ? null : video,
      lat: _lat,
      lng: _lng,
      landlordId: me.id,
      landlordName: me.name,
      landlordPhone: me.phone,
      landlordAvatarUrl: me.avatarUrl,
      nearbyServices: [
        for (final place in _nearby)
          if (!place.isEmpty) place.service,
      ],
      createdAt: e?.createdAt ?? DateTime.now().millisecondsSinceEpoch,
    );
    final keepBeds = _isEdit && _beds.text.trim() == _openedBeds;
    setState(() => _saving = true);
    try {
      await context.services.actions.saveProperty(me, prop, isEdit: _isEdit, keepBeds: keepBeds);
      if (!mounted) return;
      showToast(
        context,
        _isEdit ? context.l10n.landlordPropertyUpdated : context.l10n.landlordNewPropertyPublished,
      );
      context.go(LandlordRoutes.properties);
    } on AppFailure catch (err) {
      if (mounted) {
        setState(() => _saving = false);
        showToast(context, failureText(context.l10n, err), ToastType.error);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        showToast(context, context.l10n.landlordFormSaveFailed, ToastType.error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const gap = SizedBox(height: 16);
    final distance = _distanceKm;

    Widget half(Widget a, Widget b) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [Expanded(child: a), const SizedBox(width: 12), Expanded(child: b)],
        );

    return Scaffold(
      backgroundColor: p.surface,
      appBar: SubHeader(title: _isEdit ? context.l10n.landlordEditProperty : context.l10n.landlordAddProperty),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // Only publishing needs approval, not editing.
          if (!_isEdit) const ApprovalBanner(),
          // A hidden listing can still be edited.
          if (_e case final listing?) HiddenListingMark(listing: listing, padding: const EdgeInsets.only(bottom: 16)),
          UniTextField(
            key: const Key('title'),
            controller: _title,
            hint: context.l10n.landlordFormTitleHint,
            maxLength: 120,
          ),
          gap,
          UniTextField(
            key: const Key('address'),
            controller: _address,
            hint: context.l10n.landlordFormAddressHint,
            maxLength: 200,
          ),
          gap,
          UniDropdown<String>(
            value: _university,
            items: Catalog.selectableUniversities,
            labelOf: (u) => universityLabel(context.l10n, u),
            onChanged: (u) => setState(() => _university = u),
          ),
          gap,
          half(
            UniTextField(
              key: const Key('rent'),
              controller: _rent,
              label: context.l10n.landlordFormRentLabel,
              hint: context.l10n.landlordFormExampleAmount,
              keyboardType: TextInputType.number,
              dense: true,
            ),
            UniTextField(
              key: const Key('deposit'),
              controller: _deposit,
              label: context.l10n.landlordFormDepositLabel,
              hint: context.l10n.landlordFormExampleAmount,
              keyboardType: TextInputType.number,
              dense: true,
            ),
          ),
          gap,
          half(
            UniDropdown<PropertyType>(
              value: _type,
              items: PropertyType.values,
              labelOf: (t) => t.localized(context.l10n),
              fontSize: 14,
              bold: true,
              dense: true,
              onChanged: (t) => setState(() => _type = t),
            ),
            UniDropdown<GenderPref>(
              value: _gender,
              items: GenderPref.values,
              labelOf: (g) => g == GenderPref.any
                  ? context.l10n.landlordGenderAny
                  : context.l10n.landlordGenderOnly(g.localized(context.l10n)),
              fontSize: 14,
              bold: true,
              dense: true,
              onChanged: (g) => setState(() => _gender = g),
            ),
          ),
          gap,
          half(
            UniTextField(controller: _rooms, label: context.l10n.landlordFormRooms, keyboardType: TextInputType.number, dense: true),
            UniTextField(controller: _beds, label: context.l10n.landlordFormAvailableBeds, keyboardType: TextInputType.number, dense: true),
          ),
          gap,
          OptionalDayField(
            label: context.l10n.availableFromLabel,
            value: _availableFrom,
            emptyText: context.l10n.availableFromNotSet,
            onChanged: (day) => setState(() => _availableFrom = day),
          ),
          gap,
          FieldLabel(context.l10n.landlordFormPhotosHint, fontSize: 14, bottom: 8),
          if (_photos.isNotEmpty) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (i, url) in _photos.indexed)
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      NetImage(url: url, width: 96, height: 72, radius: 10),
                      Positioned(
                        // Inside the picture, where the whole of its touch area counts.
                        top: 0,
                        right: 0,
                        child: CircleIconBtn(
                          icon: Icons.close_rounded,
                          size: 24,
                          iconSize: 14,
                          tooltip: context.l10n.landlordFormRemovePhoto,
                          background: Colors.black87,
                          foreground: Colors.white,
                          onPressed: () => setState(() => _photos = [..._photos]..removeAt(i)),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SmallButton(
              label: _uploading ? context.l10n.landlordFormUploading : context.l10n.landlordFormUploadPhotos,
              icon: Icons.upload_rounded,
              onPressed: _uploading || _photos.length >= _maxPhotos ? null : _pickPhotos,
              background: p.primarySoft,
              foreground: p.primaryText,
              radius: 8,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: UniTextField(
                  key: const Key('photoUrl'),
                  controller: _photoUrl,
                  maxLength: 2000,
                  hint: context.l10n.landlordFormPhotoLinkHint,
                  keyboardType: TextInputType.url,
                  fontSize: 14,
                  dense: true,
                ),
              ),
              const SizedBox(width: 8),
              SmallButton(
                label: context.l10n.landlordFormAddUrl,
                onPressed: _addPhotoUrl,
                background: p.primarySoft,
                foreground: p.primaryText,
                radius: 8,
              ),
            ],
          ),
          gap,
          UniTextField(
            key: const Key('videoUrl'),
            controller: _videoUrl,
            maxLength: 2000,
            label: context.l10n.landlordFormVideoLabel,
            hint: 'https://example.com/tour.mp4',
            keyboardType: TextInputType.url,
            fontSize: 14,
            dense: true,
          ),
          gap,
          FieldLabel(context.l10n.landlordFormCostsLabel, fontSize: 14),
          UniTextField(controller: _costs, hint: context.l10n.landlordFormCostsHint, fontSize: 14, dense: true, maxLength: 500),
          const SizedBox(height: 8),
          UniTextField(controller: _rules, hint: context.l10n.landlordFormRulesHint, fontSize: 14, dense: true, maxLength: 3000),
          gap,
          FieldLabel(context.l10n.landlordFormLocationLabel, fontSize: 14, bottom: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Container(
              height: 220,
              decoration: BoxDecoration(
                border: Border.all(color: p.borderStrong),
                borderRadius: BorderRadius.circular(16),
              ),
              child: UniMap(
                key: const Key('locationMap'),
                center: _campus,
                zoom: 14,
                tileProvider: widget.tileProvider,
                // The wheel scrolls the page here; zoom with pinch, double-tap or the buttons.
                scrollWheelZoom: false,
                zoomInTooltip: context.l10n.mapZoomIn,
                zoomOutTooltip: context.l10n.mapZoomOut,
                onTap: _onMapTap,
                markers: [
                  if (_hasPin)
                    UniMapMarker(
                      lat: _lat!,
                      lng: _lng!,
                      width: 40,
                      height: 40,
                      child: const Icon(Icons.location_on, size: 36, color: AppColors.primary),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            key: const Key('distanceText'),
            distance == null
                ? context.l10n.landlordFormPlacePinHint
                : context.l10n.landlordFormDistance(distance.toStringAsFixed(1)),
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textBody),
          ),
          if (distance == null ? null : walkingTimeText(context.l10n, distance) case final walk?)
            Text(
              walk,
              key: const Key('walkingTime'),
              style: TextStyle(fontSize: 14, color: p.textSecondary),
            ),
          gap,
          FieldLabel(context.l10n.landlordFormNearbyLabel(NearbyService.maxPerListing), fontSize: 14, bottom: 8),
          for (final (i, place) in _nearby.indexed)
            Padding(
              key: ObjectKey(place),
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: UniDropdown<NearbyServiceType>(
                          key: Key('nearbyType$i'),
                          value: place.type,
                          items: NearbyServiceType.values,
                          labelOf: (t) => t.localized(context.l10n),
                          fontSize: 14,
                          bold: true,
                          dense: true,
                          onChanged: (t) => setState(() => place.type = t),
                        ),
                      ),
                      const SizedBox(width: 8),
                      CircleIconBtn(
                        key: Key('nearbyRemove$i'),
                        icon: Icons.close_rounded,
                        size: 32,
                        iconSize: 16,
                        tooltip: context.l10n.landlordFormNearbyRemove,
                        background: p.chip,
                        foreground: p.textBody,
                        onPressed: () => _removeNearby(place),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  half(
                    UniTextField(
                      key: Key('nearbyName$i'),
                      controller: place.name,
                      hint: context.l10n.landlordFormNearbyName,
                      maxLength: NearbyService.maxNameLength,
                      fontSize: 14,
                      dense: true,
                    ),
                    UniTextField(
                      key: Key('nearbyDistance$i'),
                      controller: place.distance,
                      hint: context.l10n.landlordFormNearbyDistance,
                      maxLength: NearbyService.maxDistanceLength,
                      fontSize: 14,
                      dense: true,
                    ),
                  ),
                ],
              ),
            ),
          if (_nearby.length < NearbyService.maxPerListing)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: SmallButton(
                key: const Key('nearbyAdd'),
                label: context.l10n.landlordFormNearbyAdd,
                icon: Icons.add_rounded,
                onPressed: () => setState(() => _nearby.add(_NearbyPlace())),
                background: p.primarySoft,
                foreground: p.primaryText,
                radius: 8,
              ),
            ),
          gap,
          FieldLabel(context.l10n.landlordFormAmenities, fontSize: 14, bottom: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final a in Catalog.amenities)
                ChoicePill(
                  label: amenityLabel(context.l10n, a.id, short: true),
                  selected: _amenities.contains(a.id),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  onTap: () => setState(() {
                    _amenities = _amenities.contains(a.id)
                        ? _amenities.where((x) => x != a.id).toList()
                        : [..._amenities, a.id];
                  }),
                ),
            ],
          ),
          gap,
          UniTextField(
            controller: _description,
            hint: context.l10n.landlordFormDescriptionHint,
            maxLines: 3,
            minLines: 3,
            fontSize: 14,
            maxLength: 3000,
          ),
          const SizedBox(height: 20),
          PrimaryButton(
            label: _isEdit ? context.l10n.landlordFormSaveChanges : context.l10n.landlordFormPublish,
            loading: _saving,
            fontSize: 14,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}
