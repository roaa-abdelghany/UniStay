import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:landlord_mobile/screens/dashboard_screens.dart';
import 'package:landlord_mobile/screens/property_form_screen.dart';
import 'package:landlord_mobile/state/landlord_state.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

// Hand-written fakes. The form only reads the signed-in landlord's profile before
// validation, so no listing repository is needed here.

/// A 1x1 transparent PNG, so map tiles load from memory instead of the network.
final Uint8List _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=');

class _MemoryTiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) => MemoryImage(_png);
}

class _FakeAuth implements AuthRepository {
  @override
  Stream<String?> authStateChanges() => Stream.value('landlord-1');

  @override
  String? get currentUserId => 'landlord-1';

  @override
  bool get isEmailVerified => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeUsers implements UserRepository {
  @override
  Stream<UserProfile?> watchProfile(String uid) => Stream.value(
        const UserProfile(
          id: 'landlord-1',
          name: 'Omar Hassan',
          email: 'omar@example.com',
          role: UserRole.landlord,
          phone: '0100000001',
        ),
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBookings implements BookingRepository {
  _FakeBookings(this.bookings);
  final List<Booking> bookings;

  /// What the agenda query answers.
  List<Booking> ahead = const [];

  @override
  Stream<List<Booking>> watchForLandlord(String landlordId, {required int limit}) =>
      Stream.value(bookings.take(limit).toList());

  @override
  Stream<List<Booking>> watchAcceptedAheadForLandlord(String landlordId,
      {required String fromDay, required int limit}) =>
      Stream.value(ahead);

  @override
  Stream<List<Booking>> watchPendingForLandlord(String landlordId, {required int limit}) =>
      Stream.value(bookings.where((b) => b.status == BookingStatus.pending).take(limit).toList());

  /// The ids and statuses [updateStatus] was asked for.
  final updated = <(String, BookingStatus)>[];

  @override
  Future<void> updateStatus(String bookingId, BookingStatus status,
          {required String updatedBy, String? date, String? timeSlot, String? rejectReason, String? rejectNote}) async {
    updated.add((bookingId, status));
    why.add((rejectReason, rejectNote));
  }

  /// The reason and note each [updateStatus] carried (null when none).
  final why = <(String?, String?)>[];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A repository the screens under test never call.
class _Unused
    implements
        ReviewRepository,
        ReportRepository,
        AdminRepository,
        DeviceRepository,
        PushGateway {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

UniStayServices _services(
    {BookingRepository? bookings, PropertyRepository? properties, VerificationRepository? verifications}) {
  final unused = _Unused();
  return UniStayServices(
    auth: _FakeAuth(),
    users: _FakeUsers(),
    properties: properties ?? _FakeProperties(const []),
    reviews: unused,
    bookings: bookings ?? _FakeBookings(const []),
    chat: _FakeChat(),
    notifications: _NoNotifications(),
    reports: unused,
    admin: unused,
    devices: unused,
    push: unused,
    verifications: verifications,
  );
}

/// Verification enforced, for a landlord with no record.
class _Enforced implements VerificationRepository {
  @override
  Stream<Verification?> watch(String userId) => Stream.value(null);

  @override
  Stream<bool> watchEnforced() => Stream.value(true);

  @override
  Future<Verification?> find(String userId) async => null;

  @override
  Future<bool> isEnforced() async => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The property form of a signed-in landlord while verification is enforced.
Future<_FakeProperties> _pumpEnforcedForm(WidgetTester tester, {Property? editing}) async {
  tester.view.physicalSize = const Size(900, 3600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final session = SessionCubit(auth: _FakeAuth(), users: _FakeUsers(), requiredRole: UserRole.landlord);
  addTearDown(session.close);
  final repo = _FakeProperties(const []);
  final verifications = _Enforced();
  final verification = VerificationCubit(session: session, verifications: verifications);
  addTearDown(verification.close);
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, __) => PropertyFormScreen(editing: editing, tileProvider: _MemoryTiles())),
      GoRoute(path: LandlordRoutes.properties, builder: (_, __) => const Text('properties')),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        RepositoryProvider<UniStayServices>.value(
            value: _services(properties: repo, verifications: verifications)),
        BlocProvider<SessionCubit>.value(value: session),
        BlocProvider<VerificationCubit>.value(value: verification),
      ],
      child: MaterialApp.router(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return repo;
}

class _FakeChat implements ChatRepository {
  _FakeChat([this.blocked = const []]);
  final List<BlockedUser> blocked;

  @override
  Stream<List<BlockedUser>> watchBlocked(String uid) => Stream.value(blocked);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Chooses the card or tab labelled [label] and lets the new list fade in.
Future<void> _choose(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

/// The requests screen with its cubits, over [bookings], showing the visit requests.
Future<_FakeBookings> _pumpRequests(WidgetTester tester, List<Booking> bookings,
    {List<BlockedUser> blocked = const []}) async {
  tester.view.physicalSize = const Size(900, 40000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final session = SessionCubit(auth: _FakeAuth(), users: _FakeUsers(), requiredRole: UserRole.landlord);
  addTearDown(session.close);
  final repo = _FakeBookings(bookings);
  final all = LandlordBookingsCubit(session: session, bookings: repo);
  final waiting = LandlordPendingCubit(session: session, bookings: repo);
  final agenda = LandlordAgendaCubit(session: session, bookings: repo);
  final blockedCubit = BlockedCubit(session: session, chat: _FakeChat(blocked));
  addTearDown(all.close);
  addTearDown(waiting.close);
  addTearDown(blockedCubit.close);

  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        RepositoryProvider<UniStayServices>.value(value: _services(bookings: repo)),
        BlocProvider<SessionCubit>.value(value: session),
        BlocProvider<LandlordBookingsCubit>.value(value: all),
        BlocProvider<LandlordPendingCubit>.value(value: waiting),
        BlocProvider<LandlordAgendaCubit>.value(value: agenda),
        BlocProvider<BlockedCubit>.value(value: blockedCubit),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: BookingRequestsScreen(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  await _choose(tester, 'Visit requests');
  return repo;
}

const _campus = (lat: 29.9770, lng: 30.9480); // 6th of October University

Property _listing({
  double? lat,
  double? lng,
  double distanceKm = 2.3,
  String title = 'Nile View Student Flat',
  int availableBeds = 2,
  AvailabilityStatus availability = AvailabilityStatus.available,
  int reviewCount = 0,
  bool paused = false,
  List<NearbyService> nearby = const [],
}) =>
    Property(
      paused: paused,
      id: 'p1',
      title: title,
      address: '12 Tahrir St, Giza',
      area: '12 Tahrir St',
      university: '6th of October University',
      distanceKm: distanceKm,
      monthlyRent: 3500,
      deposit: 3500,
      additionalCosts: 'Utilities per agreement',
      type: PropertyType.privateRoom,
      gender: GenderPref.any,
      furnished: true,
      rooms: 2,
      availableBeds: availableBeds,
      availability: availability,
      featured: false,
      rating: reviewCount == 0 ? 0 : 4,
      reviewCount: reviewCount,
      views: 0,
      favoritesCount: 0,
      description: 'Quiet flat.',
      rules: const [],
      amenities: const ['Wi-Fi'],
      photos: const [],
      lat: lat,
      lng: lng,
      landlordId: 'landlord-1',
      landlordName: 'Omar Hassan',
      landlordPhone: '0100000001',
      nearbyServices: nearby,
      createdAt: 1700000000000,
    );

Future<void> _pumpForm(WidgetTester tester, {Property? editing}) async {
  tester.view.physicalSize = const Size(900, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final session = SessionCubit(auth: _FakeAuth(), users: _FakeUsers(), requiredRole: UserRole.landlord);
  addTearDown(session.close);
  await tester.pumpWidget(
    BlocProvider<SessionCubit>.value(
      value: session,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,

        home: PropertyFormScreen(editing: editing, tileProvider: _MemoryTiles()),
      ),
    ),
  );
  await tester.pump();
}

Finder _fieldIn(String key) => find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextFormField));

Future<void> _enter(WidgetTester tester, String key, String text) async {
  await tester.enterText(_fieldIn(key), text);
  await tester.pump();
}

Future<void> _fillRequiredFields(WidgetTester tester) async {
  await _enter(tester, 'title', 'Nile View Student Flat');
  await _enter(tester, 'address', '12 Tahrir St, Giza');
  // A new listing starts with empty money fields (hints only), so the test supplies them.
  await _enter(tester, 'rent', '3500');
  await _enter(tester, 'deposit', '3500');
}

Future<void> _placePin(WidgetTester tester) async {
  final map = find.byKey(const Key('locationMap'));
  await tester.ensureVisible(map);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(map, warnIfMissed: false);
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _publish(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Publish Property'));
  await tester.tap(find.text('Publish Property'));
  await tester.pump();
}

class _FakeProperties implements PropertyRepository {
  _FakeProperties(this.listings);
  final List<Property> listings;

  @override
  Stream<List<Property>> watchByLandlord(String landlordId) => Stream.value(listings);

  /// What [setAvailability] was asked for.
  final availability = <(String, AvailabilityStatus, int?)>[];

  @override
  Future<void> setAvailability(String propertyId, AvailabilityStatus status,
      {int? availableBeds, String? Function()? availableFrom}) async =>
      _record(propertyId, status, availableBeds, availableFrom);

  /// The free-from day each call set: null when it left the day alone, else a function giving it.
  final fromAsked = <String?>[];
  final fromLeftAlone = <bool>[];

  void _record(String id, AvailabilityStatus status, int? beds, String? Function()? from) {
    availability.add((id, status, beds));
    fromLeftAlone.add(from == null);
    fromAsked.add(from?.call());
  }

  /// What [setPaused] was asked for.
  final pausedCalls = <(String, bool)>[];

  @override
  Future<void> setPaused(String propertyId, bool paused) async => pausedCalls.add((propertyId, paused));

  /// The listings [delete] was asked to remove.
  final deleted = <String>[];

  @override
  Future<void> delete(Property property) async => deleted.add(property.id);

  /// What [save] was asked to write.
  final saved = <(Property, bool keepBeds)>[];

  @override
  Future<String> save(Property property, {bool keepBeds = false}) async {
    saved.add((property, keepBeds));
    return property.id;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoNotifications implements NotificationRepository {
  @override
  Stream<List<AppNotification>> watch(String uid, {int limit = 0}) => Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The properties screen over [listings].
Future<_FakeProperties> _pumpProperties(WidgetTester tester, List<Property> listings) async {
  tester.view.physicalSize = const Size(900, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final session = SessionCubit(auth: _FakeAuth(), users: _FakeUsers(), requiredRole: UserRole.landlord);
  addTearDown(session.close);
  final repo = _FakeProperties(listings);
  final cubit = LandlordPropertiesCubit(session: session, properties: repo);
  addTearDown(cubit.close);
  // The cards count each listing's requests.
  final bookings = _FakeBookings(const []);
  final all = LandlordBookingsCubit(session: session, bookings: bookings);
  final waiting = LandlordPendingCubit(session: session, bookings: bookings);
  final agenda = LandlordAgendaCubit(session: session, bookings: bookings);
  addTearDown(all.close);
  addTearDown(waiting.close);

  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        RepositoryProvider<UniStayServices>.value(value: _services(properties: repo)),
        BlocProvider<SessionCubit>.value(value: session),
        BlocProvider<LandlordPropertiesCubit>.value(value: cubit),
        BlocProvider<LandlordBookingsCubit>.value(value: all),
        BlocProvider<LandlordPendingCubit>.value(value: waiting),
        BlocProvider<LandlordAgendaCubit>.value(value: agenda),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MyPropertiesScreen(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return repo;
}

/// Chooses Delete from a card's overflow menu.
Future<void> _chooseDelete(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.more_vert_rounded));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Delete'));
}

/// The edit form over a stored listing that can change while the form is open.
Future<(_FakeProperties, ValueNotifier<Property>)> _pumpEditing(WidgetTester tester, Property opened) async {
  tester.view.physicalSize = const Size(900, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final session = SessionCubit(auth: _FakeAuth(), users: _FakeUsers(), requiredRole: UserRole.landlord);
  addTearDown(session.close);
  final repo = _FakeProperties([opened]);
  final stored = ValueNotifier(opened);
  addTearDown(stored.dispose);
  final router = GoRouter(
    initialLocation: LandlordRoutes.editProperty(opened.id),
    routes: [
      GoRoute(path: LandlordRoutes.properties, builder: (_, __) => const Scaffold()),
      GoRoute(
        path: LandlordRoutes.editProperty(opened.id),
        // As PropertyFormRoute does: the same form, given the listing as it is now.
        builder: (_, __) => ValueListenableBuilder<Property>(
          valueListenable: stored,
          builder: (_, listing, __) =>
              PropertyFormScreen(key: ValueKey(listing.id), editing: listing, tileProvider: _MemoryTiles()),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        RepositoryProvider<UniStayServices>.value(value: _services(properties: repo)),
        BlocProvider<SessionCubit>.value(value: session),
      ],
      child: MaterialApp.router(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return (repo, stored);
}

Future<void> _saveChanges(WidgetTester tester) async {
  final button = find.text('Save Property Changes');
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pump();
  await tester.pump(const Duration(seconds: 4)); // let the toast timer finish
}

/// The "available beds" field, found by what it shows.
Finder _bedsField(String shown) => find.widgetWithText(TextFormField, shown);

/// The dashboard with its cubits, over [listings] and the pending [requests].
Future<void> _pumpDashboard(WidgetTester tester, List<Property> listings,
    {List<Booking> requests = const [], List<Booking> ahead = const []}) async {
  tester.view.physicalSize = const Size(900, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final session = SessionCubit(auth: _FakeAuth(), users: _FakeUsers(), requiredRole: UserRole.landlord);
  addTearDown(session.close);
  final properties = LandlordPropertiesCubit(session: session, properties: _FakeProperties(listings));
  final fakeBookings = _FakeBookings(requests)..ahead = ahead;
  final waiting = LandlordPendingCubit(session: session, bookings: fakeBookings);
  final agenda = LandlordAgendaCubit(session: session, bookings: fakeBookings);
  final blocked = BlockedCubit(session: session, chat: _FakeChat());
  final notifications = NotificationsCubit(session: session, notifications: _NoNotifications());
  addTearDown(properties.close);
  addTearDown(waiting.close);
  addTearDown(agenda.close);
  addTearDown(blocked.close);
  addTearDown(notifications.close);

  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider<SessionCubit>.value(value: session),
        BlocProvider<LandlordPropertiesCubit>.value(value: properties),
        BlocProvider<LandlordPendingCubit>.value(value: waiting),
        BlocProvider<LandlordAgendaCubit>.value(value: agenda),
        BlocProvider<BlockedCubit>.value(value: blocked),
        BlocProvider<NotificationsCubit>.value(value: notifications),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: DashboardScreen(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  // The totals count up.
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('listing performance shows the four most viewed, and the totals count every listing', (tester) async {
    Property item(String title, int views, int favorites) =>
        _listing(title: title).copyWith(views: views, favoritesCount: favorites);

    await _pumpDashboard(tester, [
      item('Fifth', 10, 1),
      item('Third', 30, 2),
      item('Sixth', 5, 9),
      item('First', 80, 0),
      item('Fourth', 20, 7),
      item('Second', 30, 4), // as many views as Third, saved more often
    ]);

    double top(String title) => tester.getTopLeft(find.text(title)).dy;
    expect(top('First'), lessThan(top('Second')));
    expect(top('Second'), lessThan(top('Third')));
    expect(top('Third'), lessThan(top('Fourth')));
    expect(find.text('Fifth'), findsNothing);
    expect(find.text('Sixth'), findsNothing);

    final bars = tester.widgetList<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect([for (final bar in bars) bar.value], [1.0, 0.375, 0.375, 0.25]);

    expect(find.text('6'), findsOneWidget); // total listings
    expect(find.text('175'), findsOneWidget); // views
    expect(find.text('23'), findsOneWidget); // favorites
    expect(find.text('Manage All'), findsOneWidget);
  });

  testWidgets('the property form in Arabic shows no stray English words', (tester) async {
    tester.view.physicalSize = const Size(900, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  
    final session = SessionCubit(auth: _FakeAuth(), users: _FakeUsers(), requiredRole: UserRole.landlord);
    addTearDown(session.close);
    await tester.pumpWidget(
      BlocProvider<SessionCubit>.value(
        value: session,
        child: MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: PropertyFormScreen(tileProvider: _MemoryTiles()),
        ),
      ),
    );
    await tester.pump();
  
    // Brand names, university names kept as stored, and the map credit are the only Latin words allowed.
    const allowed = {'UniStay', 'MSA', 'OpenStreetMap', 'OSM', 'Wi', 'Fi'};
    final latinWord = RegExp(r'[A-Za-z]{2,}');
    final stray = <String>[];
    for (final text in tester.widgetList<Text>(find.byType(Text))) {
      final s = text.data ?? text.textSpan?.toPlainText() ?? '';
    // Typed links and the third-party map credit are not app copy.
    if (s.contains('://') || s.contains('flutter_map') || s.contains('OpenStreetMap')) continue;
      for (final m in latinWord.allMatches(s)) {
        if (!allowed.contains(m.group(0))) stray.add(s);
      }
    }
    expect(stray, isEmpty);
    expect(find.text('الإيجار الشهري (جنيه مصري)'), findsOneWidget);
  });
  
  group('nearby services', () {
    Future<void> addPlace(WidgetTester tester) async {
      final add = find.byKey(const Key('nearbyAdd'));
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pump();
    }

    List<(String, NearbyServiceType, String)> places(Property p) =>
        [for (final s in p.nearbyServices) (s.name, s.type, s.distance)];

    const metro = NearbyService(name: 'Metro station', type: NearbyServiceType.transport, distance: '200 m');
    const market = NearbyService(name: 'Corner market', type: NearbyServiceType.supermarket, distance: '50 m');
    const chemist = NearbyService(name: 'Chemist', type: NearbyServiceType.pharmacy, distance: '1 km');

    testWidgets('up to three are entered with a type, name and distance, and saved', (tester) async {
      final (repo, _) = await _pumpEditing(tester, _listing());
      for (var i = 0; i < NearbyService.maxPerListing; i++) {
        await addPlace(tester);
      }
      expect(find.byKey(const Key('nearbyAdd')), findsNothing, reason: 'three is the most');

      await tester.ensureVisible(find.byKey(const Key('nearbyType0')));
      await tester.tap(find.byKey(const Key('nearbyType0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pharmacy').last);
      await tester.pumpAndSettle();
      await _enter(tester, 'nearbyName0', '  El Ezaby  ');
      await _enter(tester, 'nearbyDistance0', '120 m');
      await _enter(tester, 'nearbyName1', 'Metro station');
      await _enter(tester, 'nearbyDistance1', '200 m');
      // The third stays empty and is left out.
      await _saveChanges(tester);

      expect(places(repo.saved.single.$1), [
        ('El Ezaby', NearbyServiceType.pharmacy, '120 m'),
        ('Metro station', NearbyServiceType.transport, '200 m'),
      ]);
    });

    testWidgets('one with only a name or only a distance is refused', (tester) async {
      final (repo, _) = await _pumpEditing(tester, _listing());
      await addPlace(tester);
      await _enter(tester, 'nearbyName0', 'Metro station');
      await _saveChanges(tester);

      expect(repo.saved, isEmpty);

      await _enter(tester, 'nearbyName0', '');
      await _enter(tester, 'nearbyDistance0', '200 m');
      final button = find.text('Save Property Changes');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
      expect(find.text('Give each nearby place a name and a distance, or remove it.'), findsOneWidget);
      expect(repo.saved, isEmpty);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('stored ones are shown, kept as they are, and can be removed', (tester) async {
      // Saved before the form: no distance, which stays allowed while nobody touches it.
      const bare = NearbyService(name: 'Bus stop', type: NearbyServiceType.transport, distance: '');
      final (repo, _) = await _pumpEditing(tester, _listing(nearby: const [metro, market, bare]));
      expect(find.widgetWithText(TextFormField, 'Corner market'), findsOneWidget);

      final remove = find.byKey(const Key('nearbyRemove0'));
      await tester.ensureVisible(remove);
      await tester.tap(remove);
      await tester.pump();
      await tester.pump();

      expect(find.widgetWithText(TextFormField, 'Metro station'), findsNothing);
      expect(find.byKey(const Key('nearbyAdd')), findsOneWidget);
      await _saveChanges(tester);

      expect(places(repo.saved.single.$1), [
        ('Corner market', NearbyServiceType.supermarket, '50 m'),
        ('Bus stop', NearbyServiceType.transport, ''),
      ]);
    });

    testWidgets('a listing with three keeps them through an edit', (tester) async {
      final (repo, _) = await _pumpEditing(tester, _listing(nearby: const [metro, market, chemist]));
      await _saveChanges(tester);

      expect(repo.saved.single.$1.nearbyServices, [metro, market, chemist]);
    });
  });

  testWidgets('rejects a monthly rent of 0 with a message and does not save', (tester) async {
    await _pumpForm(tester);
    await _fillRequiredFields(tester);
    await _enter(tester, 'rent', '0');

    await _publish(tester);

    expect(find.text('Monthly rent must be a whole number from 1 to 1,000,000.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4)); // let the toast timer finish
  });

  testWidgets('rejects a tour video link that is not http or https', (tester) async {
    await _pumpForm(tester);
    await _fillRequiredFields(tester);
    await _placePin(tester);
    await _enter(tester, 'videoUrl', 'javascript:alert(1)');

    await _publish(tester);

    expect(find.text('The tour video link must start with http:// or https://.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('rejects a photo link that is not http or https', (tester) async {
    await _pumpForm(tester);
    await _enter(tester, 'photoUrl', 'ftp://example.com/room.jpg');

    await tester.ensureVisible(find.text('Add URL'));
    await tester.tap(find.text('Add URL'));
    await tester.pump();

    expect(find.text('Photo links must start with http:// or https://'), findsOneWidget);
    expect(find.byTooltip('Remove photo'), findsNothing);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('a new listing needs a pin on the map before it can be published', (tester) async {
    await _pumpForm(tester);
    await _fillRequiredFields(tester);

    await _publish(tester);

    expect(find.text('Please place the listing on the map.'), findsOneWidget);
    expect(find.text('Place the pin to calculate the distance from campus.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('tapping the map places a pin and shows the distance from campus', (tester) async {
    await _pumpForm(tester);

    await _placePin(tester);

    final text = tester.widget<Text>(find.byKey(const Key('distanceText'))).data!;
    expect(text, matches(RegExp(r'^Distance from campus: \d+\.\d km$')));
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('a legacy listing without a location keeps its stored distance', (tester) async {
    await _pumpForm(tester, editing: _listing(distanceKm: 2.3));

    expect(find.text('Distance from campus: 2.3 km'), findsOneWidget);
  });

  testWidgets('a listing with a location shows the distance computed by the domain', (tester) async {
    final lat = _campus.lat + 0.05;
    final lng = _campus.lng;
    final expected = Property.distanceFor('6th of October University', lat, lng)!.toStringAsFixed(1);
    await _pumpForm(tester, editing: _listing(lat: lat, lng: lng, distanceKm: 99));

    expect(find.text('Distance from campus: $expected km'), findsOneWidget);
  });

  testWidgets('booking requests show a Verified Student pill only for verified students', (tester) async {
    await _pumpRequests(tester, [
      _booking(id: 'b1', studentName: 'Sara Ali', studentVerified: true),
      _booking(id: 'b2', studentName: 'Youssef Adel', studentVerified: false),
    ]);

    expect(find.text('Verified Student'), findsOneWidget);
    expect(find.textContaining('Sara Ali'), findsOneWidget);
    expect(find.textContaining('Youssef Adel'), findsOneWidget);
    expect(find.text('Load more'), findsNothing);
  });

  testWidgets('a pending request whose date has passed can be rejected but not accepted', (tester) async {
    await _pumpRequests(tester, [
      _booking(id: 'b1', studentName: 'Sara Ali', studentVerified: false),
      _booking(id: 'b2', studentName: 'Youssef Adel', studentVerified: false, date: '2001-01-10'),
    ]);

    expect(find.text('Reject'), findsOneWidget);
    expect(find.text('Accept'), findsOneWidget);

    await _choose(tester, 'History');
    expect(find.textContaining('Youssef Adel'), findsOneWidget);
    expect(find.text('Reject'), findsOneWidget);
    expect(find.text('Accept'), findsNothing);
  });

  testWidgets('an expired request is labelled, left out of Needs answer and kept in History', (tester) async {
    await _pumpRequests(tester, [
      _booking(id: 'b1', studentName: 'Sara Ali', studentVerified: false),
      _booking(id: 'b2', studentName: 'Youssef Adel', studentVerified: false, date: '2001-01-10'),
      _booking(
          id: 'b3',
          studentName: 'Mona Samir',
          studentVerified: false,
          date: _daysFromNow(-40),
          kind: BookingKind.booking,
          durationMonths: 9,
          status: BookingStatus.accepted),
    ]);
    // Needs answer.
    expect(find.textContaining('Sara Ali'), findsOneWidget);
    expect(find.textContaining('Youssef Adel'), findsNothing);
    expect(find.text('Expired'), findsNothing);

    await _choose(tester, 'History');
    expect(find.textContaining('Youssef Adel'), findsOneWidget);
    expect(find.text('Expired'), findsOneWidget);
    expect(find.textContaining('Sara Ali'), findsNothing);

    // A stay under way is not history yet.
    await _choose(tester, 'Booking requests');
    expect(find.textContaining('Mona Samir'), findsNothing);
    await _choose(tester, 'Upcoming');
    expect(find.textContaining('Mona Samir'), findsOneWidget);
  });

  group('the agenda card', () {
    String day(int offset) => isoDate(DateTime.now().add(Duration(days: offset)));
    Booking accepted(String id, String name, int offset, {String slot = '10:00 AM', BookingKind kind = BookingKind.visit}) =>
        _booking(
            id: id,
            studentName: name,
            studentVerified: false,
            date: day(offset),
            kind: kind,
            status: BookingStatus.accepted,
            timeSlot: slot);

    testWidgets('lists what is coming up by day, with the visit time and the student', (tester) async {
      await _pumpDashboard(tester, const [], ahead: [
        accepted('a1', 'Sara Ali', 0, slot: '03:00 PM'),
        accepted('a2', 'Youssef Adel', 1, slot: '11:00 AM'),
        accepted('a3', 'Mona Samir', 3, kind: BookingKind.booking, slot: Booking.moveInSlot),
      ]);

      expect(find.byKey(const Key('agenda-card')), findsOneWidget);
      expect(find.text('Today and the next 7 days'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Tomorrow'), findsOneWidget);
      expect(find.text('Sara Ali · Visit'), findsOneWidget);
      expect(find.text('Mona Samir · Move-in'), findsOneWidget);
      expect(find.byKey(const Key('agenda-empty')), findsNothing);
      // Today comes before tomorrow.
      expect(tester.getTopLeft(find.text('Sara Ali · Visit')).dy,
          lessThan(tester.getTopLeft(find.text('Youssef Adel · Visit')).dy));
    });

    testWidgets('says when nothing is coming up, and leaves out what is beyond the week', (tester) async {
      await _pumpDashboard(tester, const [], ahead: [accepted('far', 'Hany Zaki', 9)]);

      expect(find.byKey(const Key('agenda-empty')), findsOneWidget);
      expect(find.textContaining('Hany Zaki'), findsNothing);
    });

    testWidgets('shows five and offers the rest', (tester) async {
      await _pumpDashboard(tester, const [], ahead: [
        for (var i = 0; i < 7; i++) accepted('b$i', 'Student $i', 1 + i % 3, slot: '1${i % 2}:00 AM'),
      ]);

      expect(find.byKey(const Key('agenda-more')), findsOneWidget);
      expect(find.text('See 2 more'), findsOneWidget);
    });

    testWidgets('counts what waits for an answer, and hides that line when nothing does', (tester) async {
      await _pumpDashboard(tester, const [], requests: [
        _booking(id: 'p1', studentName: 'Sara Ali', studentVerified: false),
        _booking(id: 'p2', studentName: 'Youssef Adel', studentVerified: false),
      ]);
      expect(find.text('Waiting for your answer: 2'), findsOneWidget);
      expect(find.byKey(const Key('agenda-review')), findsOneWidget);

      await _pumpDashboard(tester, const []);
      expect(find.byKey(const Key('agenda-waiting')), findsNothing);
    });
  });

  testWidgets('the pending counter leaves out expired requests', (tester) async {
    await _pumpDashboard(tester, const [], requests: [
      _booking(id: 'b1', studentName: 'Sara Ali', studentVerified: false),
      _booking(id: 'b2', studentName: 'Youssef Adel', studentVerified: false),
      _booking(id: 'b3', studentName: 'Mona Samir', studentVerified: false, date: '2001-01-10'),
    ]);

    // The listing, view and favourite totals are 0, so the only 2 is the counter.
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsNothing);
  });

  testWidgets('rejecting a request asks first, and only a confirmed one is rejected', (tester) async {
    final repo = await _pumpRequests(tester, [
      _booking(id: 'b1', studentName: 'Sara Ali', studentVerified: false),
    ]);

    await tester.tap(find.text('Reject'));
    await tester.pumpAndSettle();
    expect(find.text('Reject this request?'), findsOneWidget);
    expect(repo.updated, isEmpty);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repo.updated, isEmpty);

    await tester.tap(find.text('Reject'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reject').last);
    await tester.pumpAndSettle();
    expect(repo.updated, [('b1', BookingStatus.rejected)]);
    await tester.pump(const Duration(seconds: 4)); // let the toast timer finish
  });

  testWidgets('rejecting with a reason and a note sends both to the student', (tester) async {
    final repo = await _pumpRequests(tester, [
      _booking(id: 'b1', studentName: 'Sara Ali', studentVerified: false),
    ]);

    await tester.tap(find.text('Reject'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reject-note')), findsNothing, reason: 'the note comes with a reason');
    await tester.tap(find.byKey(const Key('reject-reason-date')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('reject-note')), '  Try the 20th instead  ');
    await tester.tap(find.byKey(const Key('reject-confirm')));
    await tester.pumpAndSettle();

    expect(repo.updated, [('b1', BookingStatus.rejected)]);
    expect(repo.why, [('date', 'Try the 20th instead')]);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('a reason can be taken back, and then nothing is sent', (tester) async {
    final repo = await _pumpRequests(tester, [
      _booking(id: 'b1', studentName: 'Sara Ali', studentVerified: false),
    ]);

    await tester.tap(find.text('Reject'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reject-reason-full')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reject-reason-full')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reject-confirm')));
    await tester.pumpAndSettle();

    expect(repo.updated, [('b1', BookingStatus.rejected)]);
    expect(repo.why, [('', '')]);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('pausing a listing asks first, then hides it from students', (tester) async {
    final repo = await _pumpProperties(tester, [_listing()]);
    expect(find.byKey(const ValueKey('paused-p1')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('menu-p1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pause-p1')));
    await tester.pumpAndSettle();
    expect(find.text('Pause this listing?'), findsOneWidget);
    expect(find.textContaining('Requests already made go on'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repo.pausedCalls, isEmpty);

    await tester.tap(find.byKey(const ValueKey('menu-p1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pause-p1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pause listing').last);
    await tester.pumpAndSettle();
    expect(repo.pausedCalls, [('p1', true)]);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('a paused listing says so and resumes at once, without asking', (tester) async {
    final repo = await _pumpProperties(tester, [_listing(paused: true)]);
    expect(find.byKey(const ValueKey('paused-p1')), findsOneWidget);
    expect(find.text('Paused: hidden from students'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('menu-p1')));
    await tester.pumpAndSettle();
    expect(find.text('Resume listing'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pause-p1')));
    await tester.pumpAndSettle();
    expect(find.text('Pause this listing?'), findsNothing);
    expect(repo.pausedCalls, [('p1', false)]);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('marking available asks how many beds are free, starting from one, not guessing', (tester) async {
    final repo = await _pumpProperties(
        tester, [_listing(availableBeds: 0, availability: AvailabilityStatus.fullyBooked)]);

    await tester.tap(find.text('Mark Available'));
    await tester.pumpAndSettle();
    expect(find.text('Beds free'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('beds-value'))).data, '1');
    expect(repo.availability, isEmpty, reason: 'nothing is written before the landlord answers');

    await tester.tap(find.byKey(const Key('beds-plus')));
    await tester.tap(find.byKey(const Key('beds-plus')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('availability-save')));
    await tester.pumpAndSettle();
    expect(repo.availability, [('p1', AvailabilityStatus.available, 3)]);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('marking available offers the own free beds of the listing and cannot go below one', (tester) async {
    final repo = await _pumpProperties(
        tester, [_listing(availableBeds: 3, availability: AvailabilityStatus.fullyBooked)]);

    await tester.tap(find.text('Mark Available'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('beds-value'))).data, '3');
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.byKey(const Key('beds-minus')), warnIfMissed: false);
      await tester.pump();
    }
    expect(tester.widget<Text>(find.byKey(const Key('beds-value'))).data, '1');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repo.availability, isEmpty);
  });

  testWidgets('the beds and dates editor: no free bed means fully booked, with the day beds free up', (tester) async {
    final repo = await _pumpProperties(tester, [_listing(availableBeds: 2)]);

    await tester.tap(find.byKey(const ValueKey('menu-p1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('beds-p1')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('beds-value'))).data, '2');
    await tester.tap(find.byKey(const Key('beds-minus')));
    await tester.tap(find.byKey(const Key('beds-minus')));
    await tester.pump();
    expect(tester.widget<Text>(find.byKey(const Key('beds-value'))).data, '0');
    await tester.tap(find.byKey(const Key('availability-save')));
    await tester.pumpAndSettle();

    expect(repo.availability, [('p1', AvailabilityStatus.fullyBooked, 0)]);
    expect(repo.fromLeftAlone, [false], reason: 'the editor always says what the day is');
    expect(repo.fromAsked, [null]);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('marking full leaves the bed count alone', (tester) async {
    final repo = await _pumpProperties(tester, [_listing(availableBeds: 0)]);

    await tester.tap(find.text('Mark Full'));
    await tester.pump();
    expect(repo.availability, [('p1', AvailabilityStatus.fullyBooked, null)]);
    expect(repo.fromLeftAlone, [true], reason: 'marking full does not touch the free-from day');
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('a reviewed listing is not deleted: the landlord is told why and can mark it full', (tester) async {
    final repo = await _pumpProperties(tester, [_listing(reviewCount: 2)]);

    await _chooseDelete(tester);
    await tester.pumpAndSettle();
    expect(find.text('This listing has reviews'), findsOneWidget);
    expect(find.textContaining('cannot be deleted while it has reviews'), findsOneWidget);
    expect(find.text('Delete Listing'), findsNothing);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repo.availability, isEmpty);

    await _chooseDelete(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark Full').last);
    await tester.pumpAndSettle();
    expect(repo.availability, [('p1', AvailabilityStatus.fullyBooked, null)]);
    expect(repo.deleted, isEmpty);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('a reviewed listing already marked full only gets the reason', (tester) async {
    final repo = await _pumpProperties(
        tester, [_listing(reviewCount: 1, availability: AvailabilityStatus.fullyBooked)]);

    await _chooseDelete(tester);
    await tester.pump();
    expect(find.textContaining('It is already marked full.'), findsOneWidget);
    expect(repo.availability, isEmpty);
    expect(repo.deleted, isEmpty);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('a listing without reviews is deleted once confirmed', (tester) async {
    final repo = await _pumpProperties(tester, [_listing()]);

    await _chooseDelete(tester);
    await tester.pumpAndSettle();
    expect(find.text('Delete Listing'), findsOneWidget);
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(repo.deleted, ['p1']);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('an edit that leaves the beds alone does not write them back over a bed taken meanwhile',
      (tester) async {
    final (repo, stored) = await _pumpEditing(tester, _listing(availableBeds: 1));
    await _enter(tester, 'title', 'Renamed Flat');
    // A move-in is accepted while the form is open.
    stored.value = _listing(availableBeds: 0, availability: AvailabilityStatus.fullyBooked);
    await tester.pump();

    await _saveChanges(tester);

    final (property, keepBeds) = repo.saved.single;
    expect(property.title, 'Renamed Flat');
    expect(keepBeds, isTrue);
    final written = property.toEditableMap(keepBeds: keepBeds);
    expect(written.containsKey('availableBeds'), isFalse);
    expect(written.containsKey('availability'), isFalse);
  });

  testWidgets('a changed bed count is written, with availability judged on the listing as it is now',
      (tester) async {
    final (repo, stored) = await _pumpEditing(tester, _listing(availableBeds: 1));
    stored.value = _listing(availableBeds: 0, availability: AvailabilityStatus.fullyBooked);
    await tester.pump();
    await tester.enterText(_bedsField('1'), '3');

    await _saveChanges(tester);

    final (property, keepBeds) = repo.saved.single;
    expect(keepBeds, isFalse);
    expect(property.availableBeds, 3);
    expect(property.availability, AvailabilityStatus.available);
  });

  testWidgets('a saved listing hands over the profile phone, which stays off the listing document',
      (tester) async {
    final (repo, _) = await _pumpEditing(tester, _listing());

    await _saveChanges(tester);

    final (property, keepBeds) = repo.saved.single;
    // The repository stores this one privately.
    expect(property.landlordPhone, '0100000001');
    expect(property.toMap()['landlordPhone'], '');
    expect(property.toEditableMap(keepBeds: keepBeds)['landlordPhone'], '');
  });

  testWidgets('publishing while verification is required and missing says so and saves nothing', (tester) async {
    final l = lookupAppLocalizations(const Locale('en'));
    final repo = await _pumpEnforcedForm(tester);
    expect(find.text(l.verificationBannerLandlord), findsOneWidget);

    await _fillRequiredFields(tester);
    await _placePin(tester);
    await _publish(tester);
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text(l.failureVerificationRequired), findsOneWidget);
    expect(repo.saved, isEmpty);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('editing a listing needs no verification and shows no banner', (tester) async {
    final l = lookupAppLocalizations(const Locale('en'));
    final repo = await _pumpEnforcedForm(tester, editing: _listing(lat: _campus.lat, lng: _campus.lng));
    expect(find.text(l.verificationBannerLandlord), findsNothing);

    final save = find.widgetWithText(PrimaryButton, l.landlordFormSaveChanges);
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pump(const Duration(milliseconds: 400));

    expect(repo.saved, hasLength(1));
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('requests are read a page at a time', (tester) async {
    await _pumpRequests(tester, [
      for (var i = 0; i < PageSizes.bookings + 3; i++)
        _booking(id: 'b$i', studentName: 'Student $i', studentVerified: false),
    ]);

    expect(find.text('Reject'), findsNWidgets(PageSizes.bookings));
    await tester.tap(find.text('Load more'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Reject'), findsNWidgets(PageSizes.bookings + 3));
    expect(find.text('Load more'), findsNothing);
  });

  testWidgets("a blocked student's requests are hidden and can be unblocked", (tester) async {
    await _pumpRequests(
      tester,
      [
        _booking(id: 'b1', studentName: 'Sara Ali', studentVerified: false),
        _booking(id: 'b2', studentName: 'Youssef Adel', studentVerified: false),
      ],
      blocked: const [BlockedUser(id: 'student-b2', name: 'Youssef Adel', createdAt: 1)],
    );

    expect(find.textContaining('Sara Ali'), findsOneWidget);
    expect(find.textContaining('Youssef Adel'), findsNothing);

    await tester.tap(find.text('Blocked people (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Youssef Adel'), findsOneWidget);
    expect(find.text('Unblock'), findsOneWidget);
  });
}

String _daysFromNow(int days) => isoDate(DateTime.now().add(Duration(days: days)));

Booking _booking({
  required String id,
  required String studentName,
  required bool studentVerified,
  String date = '2030-01-10',
  BookingKind kind = BookingKind.visit,
  int? durationMonths,
  BookingStatus status = BookingStatus.pending,
  String timeSlot = '10:00',
}) =>
    Booking(
      id: id,
      propertyId: 'p1',
      propertyTitle: 'Nile View Student Flat',
      propertyPhoto: '',
      propertyRent: 3500,
      studentId: 'student-$id',
      studentName: studentName,
      studentPhone: '',
      landlordId: 'landlord-1',
      kind: kind,
      date: date,
      timeSlot: timeSlot,
      durationMonths: durationMonths,
      roomOption: 'Private Room',
      notes: '',
      status: status,
      createdAt: 1700000000000,
      studentVerified: studentVerified,
    );
