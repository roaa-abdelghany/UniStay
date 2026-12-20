import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart' show TileProvider;
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';

import '../services/places_service.dart';

/// What the landlord chose on the map.
class PickedLocation {
  const PickedLocation({required this.lat, required this.lng, this.address});

  final double lat;
  final double lng;

  /// The address of the position when it could be found.
  final String? address;
}

/// A full-screen map to choose a position on: search a place and pick one of the suggestions, tap the map, or paste
/// a map link. Pops with a [PickedLocation], or null when closed.
class LocationPickerScreen extends StatefulWidget {
  const LocationPickerScreen({
    super.key,
    required this.initialCenter,
    this.initialPin,
    this.title,
    this.tileProvider,
    this.places,
  });

  /// Where the map opens: the campus, or the pin already placed.
  final ({double lat, double lng}) initialCenter;
  final ({double lat, double lng})? initialPin;
  final String? title;
  final TileProvider? tileProvider;
  final PlacesService? places;

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  late final PlacesService _places = widget.places ?? PlacesService();
  final _map = UniMapController();
  final _search = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  int _requests = 0;

  ({double lat, double lng})? _pin;
  String? _address;
  List<PlaceSuggestion> _suggestions = const [];
  bool _searching = false;
  bool _resolving = false;

  bool get _ar => context.l10n.localeName.startsWith('ar');
  String _t(String en, String ar) => _ar ? ar : en;

  @override
  void initState() {
    super.initState();
    _pin = widget.initialPin;
    if (_pin != null) unawaited(_lookUpAddress());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _map.dispose();
    _search.dispose();
    _focus.dispose();
    if (widget.places == null) _places.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    if (text.trim().length < 2) {
      setState(() {
        _suggestions = const [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 400), () => _runSearch(text));
  }

  Future<void> _runSearch(String text) async {
    final id = ++_requests;
    final around = _pin ?? widget.initialCenter;
    final found = await _places.search(text, nearLat: around.lat, nearLng: around.lng);
    if (!mounted || id != _requests) return;
    setState(() {
      _suggestions = found;
      _searching = false;
    });
  }

  void _place(double lat, double lng, {String? address, bool moveCamera = false}) {
    setState(() {
      _pin = (lat: lat, lng: lng);
      _address = address;
    });
    if (moveCamera) _map.move(lat, lng, 17);
    if (address == null) unawaited(_lookUpAddress());
  }

  Future<void> _lookUpAddress() async {
    final pin = _pin;
    if (pin == null) return;
    setState(() => _resolving = true);
    final address = await _places.addressOf(pin.lat, pin.lng);
    if (!mounted || _pin != pin) return;
    setState(() {
      _address = address;
      _resolving = false;
    });
  }

  void _choose(PlaceSuggestion s) {
    _focus.unfocus();
    setState(() => _suggestions = const []);
    _search.text = s.name;
    _place(s.lat, s.lng, address: s.label, moveCamera: true);
  }

  /// A map link (or two numbers) in the search box or on the clipboard puts the pin there.
  Future<void> _usePastedLink() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = (_search.text.trim().isNotEmpty && _search.text.contains(RegExp(r'[/@,]')))
        ? _search.text
        : (data?.text ?? '');
    if (!mounted) return;
    setState(() => _resolving = true);
    final found = await _places.positionIn(text);
    if (!mounted) return;
    setState(() => _resolving = false);
    if (found == null) {
      showToast(
        context,
        _t('No location found in the link. Copy a Google Maps link (or "lat, lng") and try again.',
            'لم نجد موقعًا في اللينك. انسخ لينك من Google Maps (أو "lat, lng") وجرّب تاني.'),
        ToastType.error,
      );
      return;
    }
    _focus.unfocus();
    _place(found.lat, found.lng, moveCamera: true);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final pin = _pin;
    final media = MediaQuery.of(context);
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: UniMap(
              key: const Key('pickerMap'),
              center: widget.initialPin ?? widget.initialCenter,
              zoom: widget.initialPin == null ? 14 : 17,
              controller: _map,
              tileProvider: widget.tileProvider,
              onTap: (lat, lng) {
                _focus.unfocus();
                _place(lat, lng);
              },
              attributionInset: 150,
              markers: [
                if (pin != null)
                  UniMapMarker(
                    lat: pin.lat,
                    lng: pin.lng,
                    width: 56,
                    height: 56,
                    above: true,
                    child: const Align(
                      alignment: Alignment.bottomCenter,
                      child: Icon(Icons.location_on, size: 48, color: AppColors.primary),
                    ),
                  ),
              ],
            ),
          ),
          // Search, suggestions and the link button, over the top of the map.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Material(
                      elevation: 4,
                      color: p.surface,
                      borderRadius: BorderRadius.circular(16),
                      child: Row(
                        children: [
                          IconButton(
                            onPressed: () => Navigator.of(context).maybePop(),
                            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                            icon: const Icon(Icons.arrow_back_rounded),
                          ),
                          Expanded(
                            child: TextField(
                              key: const Key('placeSearch'),
                              controller: _search,
                              focusNode: _focus,
                              onChanged: _onChanged,
                              textInputAction: TextInputAction.search,
                              style: TextStyle(fontSize: 15, color: p.textPrimary),
                              decoration: InputDecoration(
                                hintText: widget.title ?? _t('Search a place, street or landmark', 'ابحث عن مكان أو شارع أو معلم'),
                                hintStyle: TextStyle(color: p.textMuted),
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                filled: false,
                                isDense: true,
                              ),
                            ),
                          ),
                          if (_searching)
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 12),
                              child: SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                            )
                          else if (_search.text.isNotEmpty)
                            IconButton(
                              onPressed: () => setState(() {
                                _search.clear();
                                _suggestions = const [];
                              }),
                              icon: const Icon(Icons.close_rounded),
                            ),
                        ],
                      ),
                    ),
                    if (_suggestions.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Material(
                          elevation: 4,
                          color: p.surface,
                          borderRadius: BorderRadius.circular(16),
                          clipBehavior: Clip.antiAlias,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxHeight: media.size.height * 0.42),
                            child: ListView.separated(
                              shrinkWrap: true,
                              padding: EdgeInsets.zero,
                              itemCount: _suggestions.length,
                              separatorBuilder: (_, __) => Divider(height: 1, color: p.border),
                              itemBuilder: (_, i) {
                                final s = _suggestions[i];
                                return ListTile(
                                  key: Key('suggestion$i'),
                                  dense: true,
                                  leading: const Icon(Icons.place_outlined, color: AppColors.primary),
                                  title: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                                  subtitle: s.subtitle.isEmpty
                                      ? null
                                      : Text(s.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                                  onTap: () => _choose(s),
                                );
                              },
                            ),
                          ),
                        ),
                      )
                    else if (!_searching && _search.text.trim().length >= 2 && _focus.hasFocus)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Material(
                          elevation: 4,
                          color: p.surface,
                          borderRadius: BorderRadius.circular(16),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Text(
                              _t('No places found. Try another spelling, or tap the map.',
                                  'لا توجد أماكن. جرّب كتابة تانية أو اضغط على الخريطة.'),
                              style: TextStyle(color: p.textSecondary),
                            ),
                          ),
                        ),
                      ),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Material(
                          color: p.surface,
                          elevation: 3,
                          shape: const StadiumBorder(),
                          child: InkWell(
                            key: const Key('pasteLink'),
                            customBorder: const StadiumBorder(),
                            onTap: _resolving ? null : _usePastedLink,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.link_rounded, size: 18, color: AppColors.primary),
                                  const SizedBox(width: 6),
                                  Text(
                                    _t('Paste a map link', 'الصق لينك الموقع'),
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primary),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // The chosen place and the button, over the bottom.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 14 + media.padding.bottom),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 16)],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(pin == null ? Icons.touch_app_outlined : Icons.location_on, color: AppColors.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: pin == null
                            ? Text(
                                _t('Tap the map, search, or paste a link to place the pin.',
                                    'اضغط على الخريطة أو ابحث أو الصق لينك لتحديد الموقع.'),
                                style: TextStyle(color: p.textSecondary),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _address ?? (_resolving ? _t('Finding the address…', 'جارٍ تحديد العنوان…') : _t('Pin placed', 'تم تحديد الموقع')),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontWeight: FontWeight.w700, color: p.textPrimary),
                                  ),
                                  Text(
                                    '${pin.lat.toStringAsFixed(5)}, ${pin.lng.toStringAsFixed(5)}',
                                    style: TextStyle(fontSize: 12, color: p.textMuted),
                                  ),
                                ],
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  PrimaryButton(
                    key: const Key('confirmLocation'),
                    label: _t('Confirm location', 'تأكيد الموقع'),
                    onPressed: pin == null
                        ? null
                        : () => Navigator.of(context).pop(PickedLocation(lat: pin.lat, lng: pin.lng, address: _address)),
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
