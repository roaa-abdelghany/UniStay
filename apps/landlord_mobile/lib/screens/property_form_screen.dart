import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import '../services/places_service.dart';
import '../state/landlord_state.dart';
import '../widgets/hidden_listing_mark.dart';
import 'location_picker_screen.dart';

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
  static const _maxPhotos = 12;

  bool get _ar => context.l10n.localeName.startsWith('ar');
  String _t(String en, String ar) => _ar ? ar : en;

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
  final _linkText = TextEditingController();
  final _customAmenity = TextEditingController();
  late String? _video = _e?.videoUrl;
  bool _uploadingVideo = false;
  bool _resolvingLink = false;
  // The campus position of a university the landlord wrote themselves.
  ({double lat, double lng})? _campusPin;
  // The first day a free bed can be taken; null when the listing does not say.
  late String? _availableFrom = _e?.availableFrom;
  late final _costs = TextEditingController(text: _e?.additionalCosts ?? '');
  late final _rules = TextEditingController(text: (_e?.rules ?? const <String>[]).join(', '));
  late final _description = TextEditingController(text: _e?.description ?? '');

  late String _university = (_e?.university.trim().isNotEmpty ?? false) ? _e!.university : Catalog.defaultUniversity;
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

  /// A university the landlord wrote themselves, which has no campus position in the catalog.
  bool get _customUniversity => !Catalog.selectableUniversities.contains(_university);

  /// The map opens on the chosen university's campus.
  ({double lat, double lng}) get _campus =>
      Catalog.locationOf(_university) ?? _campusPin ?? Catalog.locationOf(Catalog.defaultUniversity)!;

  /// Distance from the campus to the pin, computed by the domain. A listing of a university written by the landlord
  /// is measured from the campus position they placed. Before a pin is placed, a legacy listing keeps its stored
  /// distance and a new listing has none.
  double? get _distanceKm {
    if (!_hasPin) return _e?.distanceKm;
    if (_customUniversity) {
      final campus = _campusPin;
      if (campus == null) return _e?.distanceKm;
      return (haversineKm(campus.lat, campus.lng, _lat!, _lng!) * 10).round() / 10;
    }
    return Property.distanceFor(_university, _lat, _lng) ?? _e?.distanceKm;
  }

  @override
  void dispose() {
    for (final c in [
      _title, _address, _rent, _deposit, _rooms, _beds, _linkText, _customAmenity, _costs, _rules, _description,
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

  /// Adds photos from the gallery (several at once) or the camera, storing each as soon as it is picked.
  Future<void> _addPhotos() async {
    final me = context.read<SessionCubit>().state.profile;
    if (me == null) return;
    final room = _maxPhotos - _photos.length;
    if (room <= 0) {
      showToast(context, context.l10n.landlordFormPhotoLimit(_maxPhotos), ToastType.error);
      return;
    }
    final source = await _chooseSource(video: false);
    if (source == null || !mounted) return;
    try {
      final picker = ImagePicker();
      final List<XFile> files;
      if (source == ImageSource.camera) {
        final one = await picker.pickImage(source: ImageSource.camera, maxWidth: 1600, imageQuality: 85);
        files = [if (one != null) one];
      } else {
        files = await picker.pickMultiImage(maxWidth: 1600, imageQuality: 85);
      }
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

  /// Gallery or camera.
  Future<ImageSource?> _chooseSource({required bool video}) => showModalBottomSheet<ImageSource>(
        context: context,
        showDragHandle: true,
        builder: (sheet) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: Text(video
                    ? _t('Choose a video from the gallery', 'اختيار فيديو من المعرض')
                    : _t('Choose from gallery', 'اختيار من المعرض')),
                onTap: () => Navigator.pop(sheet, ImageSource.gallery),
              ),
              ListTile(
                leading: Icon(video ? Icons.videocam_outlined : Icons.photo_camera_outlined),
                title: Text(video ? _t('Record a video', 'تصوير فيديو') : _t('Take a photo', 'التقاط صورة')),
                onTap: () => Navigator.pop(sheet, ImageSource.camera),
              ),
            ],
          ),
        ),
      );

  /// Picks a video and stores it; the listing keeps its link.
  Future<void> _addVideo() async {
    final me = context.read<SessionCubit>().state.profile;
    if (me == null) return;
    final source = await _chooseSource(video: true);
    if (source == null || !mounted) return;
    try {
      final file = await ImagePicker().pickVideo(source: source, maxDuration: const Duration(minutes: 3));
      if (file == null || !mounted) return;
      setState(() => _uploadingVideo = true);
      final url = await context.services.actions.uploadVideo(
        me.id,
        fileName: file.name,
        path: kIsWeb ? null : file.path,
        bytes: kIsWeb ? await file.readAsBytes() : null,
      );
      if (!mounted) return;
      setState(() => _video = url);
      showToast(context, _t('Video uploaded', 'تم رفع الفيديو'));
    } on AppFailure catch (e) {
      if (mounted) showToast(context, failureText(context.l10n, e), ToastType.error);
    } catch (_) {
      if (mounted) {
        showToast(context, _t('The video could not be uploaded. Try again.', 'تعذّر رفع الفيديو. حاول مرة أخرى.'),
            ToastType.error);
      }
    } finally {
      if (mounted) setState(() => _uploadingVideo = false);
    }
  }

  /// Opens the full-screen map to place the listing's pin.
  Future<void> _chooseOnMap() async {
    final picked = await Navigator.of(context).push<PickedLocation>(
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          initialCenter: _campus,
          initialPin: _hasPin ? (lat: _lat!, lng: _lng!) : null,
          tileProvider: widget.tileProvider,
        ),
      ),
    );
    if (picked == null || !mounted) return;
    _setPin(picked.lat, picked.lng, address: picked.address);
  }

  /// Chooses where the university is, for one the landlord wrote themselves.
  Future<void> _chooseCampus() async {
    final picked = await Navigator.of(context).push<PickedLocation>(
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          initialCenter:
              _campusPin ?? (_hasPin ? (lat: _lat!, lng: _lng!) : Catalog.locationOf(Catalog.defaultUniversity)!),
          initialPin: _campusPin,
          title: _t('Search for the university', 'ابحث عن الجامعة'),
          tileProvider: widget.tileProvider,
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _campusPin = (lat: picked.lat, lng: picked.lng));
  }

  void _setPin(double lat, double lng, {String? address}) {
    setState(() {
      _lat = lat;
      _lng = lng;
      // The address is filled in for the landlord only when they have not written one.
      if (address != null && _address.text.trim().isEmpty) _address.text = address;
    });
  }

  /// Reads a pasted map link (or two numbers) and puts the pin there.
  Future<void> _useLink() async {
    final text = _linkText.text.trim();
    if (text.isEmpty) return;
    setState(() => _resolvingLink = true);
    final places = PlacesService();
    try {
      final found = await places.positionIn(text);
      if (!mounted) return;
      if (found == null) {
        showToast(
          context,
          _t('No location found in the link. Copy a Google Maps link and try again.',
              'لم نجد موقعًا في اللينك. انسخ لينك من Google Maps وجرّب تاني.'),
          ToastType.error,
        );
        return;
      }
      _setPin(found.lat, found.lng);
      _linkText.clear();
      FocusScope.of(context).unfocus();
      showToast(context, _t('Location set from the link', 'تم تحديد الموقع من اللينك'));
      final address = await places.addressOf(found.lat, found.lng);
      if (mounted && address != null && _address.text.trim().isEmpty) setState(() => _address.text = address);
    } finally {
      places.dispose();
      if (mounted) setState(() => _resolvingLink = false);
    }
  }

  void _addCustomAmenity() {
    final text = _customAmenity.text.trim();
    if (text.isEmpty) return;
    if (text.length > 40) {
      showToast(context, _t('Keep it under 40 letters.', 'اكتبها في أقل من 40 حرف.'), ToastType.error);
      return;
    }
    if (_amenities.any((a) => a.toLowerCase() == text.toLowerCase())) {
      _customAmenity.clear();
      return;
    }
    if (_amenities.length >= 30) {
      showToast(context, _t('You can add up to 30 facilities.', 'الحد الأقصى 30 مرفق.'), ToastType.error);
      return;
    }
    setState(() => _amenities = [..._amenities, text]);
    _customAmenity.clear();
  }

  /// Adds a nearby service of [type] with [name] ready; the landlord writes the distance.
  void _addNearby(NearbyServiceType type, String name) {
    if (_nearby.length >= NearbyService.maxPerListing) {
      showToast(
        context,
        _t('You can add up to ${NearbyService.maxPerListing} places.', 'الحد الأقصى ${NearbyService.maxPerListing} أماكن.'),
        ToastType.error,
      );
      return;
    }
    setState(() => _nearby.add(_NearbyPlace()
      ..type = type
      ..name.text = name));
  }

  /// The places a landlord picks from first, with the kind each is stored as.
  static const _nearbySuggestions = <(NearbyServiceType, String, String)>[
    (NearbyServiceType.transport, 'Metro station', 'محطة مترو'),
    (NearbyServiceType.transport, 'Bus stop', 'موقف أتوبيس'),
    (NearbyServiceType.supermarket, 'Supermarket', 'سوبر ماركت'),
    (NearbyServiceType.pharmacy, 'Pharmacy', 'صيدلية'),
    (NearbyServiceType.hospital, 'Hospital', 'مستشفى'),
    (NearbyServiceType.restaurant, 'Restaurant', 'مطعم'),
    (NearbyServiceType.cafe, 'Cafe', 'كافيه'),
    (NearbyServiceType.bank, 'Bank / ATM', 'بنك / ATM'),
    (NearbyServiceType.mosque, 'Mosque', 'مسجد'),
    (NearbyServiceType.gym, 'Gym', 'جيم'),
    (NearbyServiceType.laundry, 'Laundry', 'مغسلة'),
  ];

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
    // A new listing has a location: the landlord cannot leave it empty.
    // A listing saved before pins stay editable as it is, until its university changes.
    if (!_hasPin && (!_isEdit || _university != _e!.university)) return context.l10n.landlordFormPlacePin;
    // A university the landlord wrote needs its own position, to measure the distance from.
    if (_customUniversity && _campusPin == null && (!_isEdit || _university != _e!.university)) {
      return _t("Choose the university's location on the map.", 'حدّد موقع الجامعة على الخريطة.');
    }
    for (final place in _nearby.where((p) => !p.isEmpty)) {
      if (place.isIncomplete) return context.l10n.landlordFormNearbyIncomplete;
      if (!place.service.fitsRules) return context.l10n.landlordFormNearbyTooLong;
    }
    return null;
  }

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
    final video = _video ?? '';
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
      pausedByOwner: _e?.pausedByOwner ?? false,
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
          UniversityField(
            value: _university,
            allowCustom: true,
            onChanged: (u) => setState(() => _university = u),
          ),
          if (_customUniversity) ...[
            const SizedBox(height: 8),
            OutlineBrandButton(
              key: const Key('campusLocation'),
              label: _campusPin == null
                  ? _t('Choose the university location on the map', 'حدّد موقع الجامعة على الخريطة')
                  : _t('University location set. Tap to change', 'تم تحديد موقع الجامعة. اضغط للتغيير'),
              onPressed: _chooseCampus,
            ),
          ],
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
          // ---- Photos ----
          FieldLabel(context.l10n.landlordFormPhotosHint, fontSize: 14, bottom: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (i, url) in _photos.indexed)
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    NetImage(url: url, width: 96, height: 72, radius: 10),
                    if (i == 0)
                      PositionedDirectional(
                        start: 4,
                        bottom: 4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(6)),
                          child: Text(_t('Cover', 'الغلاف'),
                              style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
                        ),
                      ),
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
              if (_photos.length < _maxPhotos)
                InkWell(
                  key: const Key('addPhotos'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: _uploading ? null : _addPhotos,
                  child: Container(
                    width: 96,
                    constraints: const BoxConstraints(minHeight: 72),
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    // No outline: the soft fill already says it is a button, and an outline of a second colour made the
                    // accessibility check's contrast reading depend on how many pixels the small Arabic label painted.
                    decoration: BoxDecoration(
                      color: p.primarySoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: _uploading
                        ? const Center(child: SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5)))
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.add_a_photo_outlined, color: p.primaryText),
                              const SizedBox(height: 4),
                              Text(_t('Add photos', 'إضافة صور'),
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: p.primaryText)),
                            ],
                          ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _t('Up to $_maxPhotos photos. The first one is the cover.', 'حتى $_maxPhotos صورة. أول صورة هي الغلاف.'),
            style: TextStyle(fontSize: 12, color: p.textMuted),
          ),
          gap,
          // ---- Video ----
          FieldLabel(_t('Tour video (optional)', 'فيديو للشقة (اختياري)'), fontSize: 14, bottom: 8),
          if (_video != null && _video!.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.surfaceMuted,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: p.borderStrong),
              ),
              child: Row(
                children: [
                  const Icon(Icons.videocam_rounded, color: AppColors.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(_t('Video added', 'تمت إضافة الفيديو'),
                        style: TextStyle(fontWeight: FontWeight.w600, color: p.textPrimary)),
                  ),
                  TextButton(
                    onPressed: _uploadingVideo ? null : _addVideo,
                    child: Text(_t('Replace', 'استبدال')),
                  ),
                  CircleIconBtn(
                    icon: Icons.close_rounded,
                    size: 32,
                    iconSize: 16,
                    tooltip: _t('Remove video', 'حذف الفيديو'),
                    background: p.chip,
                    foreground: p.textBody,
                    onPressed: () => setState(() => _video = null),
                  ),
                ],
              ),
            )
          else
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: SmallButton(
                key: const Key('addVideo'),
                label: _uploadingVideo ? _t('Uploading video…', 'جارٍ رفع الفيديو…') : _t('Upload a video', 'رفع فيديو'),
                icon: Icons.video_call_outlined,
                onPressed: _uploadingVideo ? null : _addVideo,
                background: p.primarySoft,
                foreground: p.primaryText,
                radius: 8,
              ),
            ),
          gap,
          FieldLabel(context.l10n.landlordFormCostsLabel, fontSize: 14),
          UniTextField(controller: _costs, hint: context.l10n.landlordFormCostsHint, fontSize: 14, dense: true, maxLength: 500),
          const SizedBox(height: 8),
          UniTextField(controller: _rules, hint: context.l10n.landlordFormRulesHint, fontSize: 14, dense: true, maxLength: 3000),
          gap,
          // ---- Location ----
          FieldLabel(context.l10n.landlordFormLocationLabel, fontSize: 14, bottom: 6),
          Text(
            _t('Required. Search a place, choose it on the full map, or paste a map link.',
                'مطلوب. ابحث عن مكان أو اختره من الخريطة الكاملة أو الصق لينك الموقع.'),
            style: TextStyle(fontSize: 12, color: p.textMuted),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              children: [
                Container(
                  height: 200,
                  decoration: BoxDecoration(
                    border: Border.all(color: p.borderStrong),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: IgnorePointer(
                    // A tap opens the full map; the small one only previews.
                    child: UniMap(
                      key: Key('locationMap${_lat ?? 0}${_lng ?? 0}'),
                      center: _hasPin ? (lat: _lat!, lng: _lng!) : _campus,
                      zoom: _hasPin ? 16 : 14,
                      tileProvider: widget.tileProvider,
                      interactive: false,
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
                Positioned.fill(
                  child: Material(
                    color: Colors.transparent,
                    child: Semantics(
                      button: true,
                      label: _hasPin ? _t('Change the location on the map', 'تغيير الموقع على الخريطة') : _t('Choose the location on the map', 'اختيار الموقع من الخريطة'),
                      child: InkWell(key: const Key('openMapPicker'), onTap: _chooseOnMap),
                    ),
                  ),
                ),
                PositionedDirectional(
                  end: 10,
                  bottom: 10,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(999)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.fullscreen_rounded, size: 16, color: Colors.white),
                          const SizedBox(width: 6),
                          Text(_hasPin ? _t('Change on map', 'تغيير على الخريطة') : _t('Choose on map', 'اختيار من الخريطة'),
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: UniTextField(
                  key: const Key('mapLink'),
                  controller: _linkText,
                  hint: _t('Paste a Google Maps link', 'الصق لينك Google Maps'),
                  keyboardType: TextInputType.url,
                  fontSize: 14,
                  dense: true,
                ),
              ),
              const SizedBox(width: 8),
              SmallButton(
                key: const Key('useMapLink'),
                label: _resolvingLink ? '…' : _t('Use link', 'استخدم'),
                onPressed: _resolvingLink ? null : _useLink,
                background: p.primarySoft,
                foreground: p.primaryText,
                radius: 8,
              ),
            ],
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
          // ---- Nearby services ----
          FieldLabel(context.l10n.landlordFormNearbyLabel(NearbyService.maxPerListing), fontSize: 14, bottom: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (type, en, ar) in _nearbySuggestions)
                ChoicePill(
                  icon: AmenityIcons.service(type),
                  label: _ar ? ar : en,
                  selected: false,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  onTap: () => _addNearby(type, _ar ? ar : en),
                ),
            ],
          ),
          const SizedBox(height: 12),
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
                label: _t('Add another place', 'إضافة مكان آخر'),
                icon: Icons.add_rounded,
                onPressed: () => setState(() => _nearby.add(_NearbyPlace()..type = NearbyServiceType.other)),
                background: p.primarySoft,
                foreground: p.primaryText,
                radius: 8,
              ),
            ),
          gap,
          // ---- Facilities ----
          FieldLabel(context.l10n.landlordFormAmenities, fontSize: 14, bottom: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final id in [
                ...Catalog.amenities.map((a) => a.id),
                ...Catalog.extraAmenityArabic.keys,
                // What the landlord wrote themselves.
                ..._amenities.where((a) =>
                    !Catalog.amenities.any((x) => x.id == a) && !Catalog.extraAmenityArabic.containsKey(a)),
              ])
                ChoicePill(
                  icon: AmenityIcons.of(id),
                  label: amenityLabel(context.l10n, id, short: true),
                  selected: _amenities.contains(id),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  onTap: () => setState(() {
                    _amenities = _amenities.contains(id) ? _amenities.where((x) => x != id).toList() : [..._amenities, id];
                  }),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: UniTextField(
                  key: const Key('customAmenity'),
                  controller: _customAmenity,
                  hint: _t('Add a facility that is not listed', 'أضف مرفق غير موجود في القائمة'),
                  maxLength: 40,
                  fontSize: 14,
                  dense: true,
                  textInputAction: TextInputAction.done,
                ),
              ),
              const SizedBox(width: 8),
              SmallButton(
                key: const Key('addAmenity'),
                label: _t('Add', 'إضافة'),
                icon: Icons.add_rounded,
                onPressed: _addCustomAmenity,
                background: p.primarySoft,
                foreground: p.primaryText,
                radius: 8,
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
