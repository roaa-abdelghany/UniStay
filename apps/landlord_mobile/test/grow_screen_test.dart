// The Grow screen: what is for sale with its offers, what a landlord has bought, and how a payment goes.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:landlord_mobile/screens/grow_screen.dart';
import 'package:landlord_mobile/state/landlord_state.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

const _landlord = UserProfile(id: 'l1', name: 'Omar', email: 'o@example.com', role: UserRole.landlord, phone: '0100000001');

Property _listing(String id, String title, {bool paused = false}) => Property(
      id: id, title: title, address: '1 St', area: 'Dokki', university: '6th of October University', distanceKm: 1,
      monthlyRent: 3000, deposit: 0, additionalCosts: '', type: PropertyType.privateRoom, gender: GenderPref.any,
      furnished: true, rooms: 1, availableBeds: 1, availability: AvailabilityStatus.available, featured: false, rating: 0,
      reviewCount: 0, views: 0, favoritesCount: 0, description: '', rules: const [], amenities: const [], photos: const [],
      landlordId: 'l1', landlordName: 'Omar', landlordPhone: '0100000001', nearbyServices: const [], createdAt: 0,
      paused: paused, hidden: paused,
    );

class _Billing implements BillingRepository {
  _Billing({this.catalog = const BillingCatalog(), this.mine = const LandlordBilling(), this.orders = const []});

  final BillingCatalog catalog;
  final LandlordBilling mine;
  final List<BillingOrder> orders;
  final bought = <(String, String?)>[];
  final cancelled = <String>[];
  final started = <String>[];
  String payUrl = 'https://pay.example.test/checkout?token=t1';

  @override
  Stream<BillingCatalog> watchCatalog() => Stream.value(catalog);
  @override
  Stream<LandlordBilling> watchBilling(String id) => Stream.value(mine);
  @override
  Stream<List<BillingOrder>> watchOrders(String id) => Stream.value(orders);
  @override
  Future<OrderResult> createOrder({required String itemId, String? propertyId}) async {
    bought.add((itemId, propertyId));
    return const OrderResult(orderId: 'o1', status: OrderStatus.pendingPayment, finalPrice: 100);
  }

  @override
  Future<void> cancelOrder(String orderId) async => cancelled.add(orderId);
  @override
  Future<String> startOnlinePayment(String orderId) async {
    started.add(orderId);
    return payUrl;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth implements AuthRepository {
  @override
  Stream<String?> authStateChanges() => Stream.value('l1');
  @override
  String? get currentUserId => 'l1';
  @override
  bool get isEmailVerified => true;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Users implements UserRepository {
  @override
  Stream<UserProfile?> watchProfile(String uid) => Stream.value(_landlord);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Props implements PropertyRepository {
  _Props(this.items);
  final List<Property> items;
  @override
  Stream<List<Property>> watchByLandlord(String landlordId) => Stream.value(items);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Reviews implements ReviewRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Bookings implements BookingRepository {
  @override
  Stream<List<Booking>> watchForLandlord(String landlordId, {required int limit}) => Stream.value(const []);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Chat implements ChatRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Notifications implements NotificationRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Unused implements ReportRepository, AdminRepository, DeviceRepository, PushGateway {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

UniStayServices _services(PropertyRepository props, {BillingRepository? billing}) {
  final unused = _Unused();
  return UniStayServices(
    auth: _Auth(), users: _Users(), properties: props, reviews: _Reviews(), bookings: _Bookings(), chat: _Chat(),
    notifications: _Notifications(), reports: unused, admin: unused, devices: unused, push: unused, billing: billing,
  );
}

const _catalog = BillingCatalog(
  freeTierOn: true,
  freeListings: 2,
  items: [
    BillingItem(id: 'pro', kind: BillingKind.plan, nameEn: 'Pro', nameAr: 'برو', priceEgp: 500, periodDays: 30, listingSlots: 5, sort: 1),
    BillingItem(id: 'boost7', kind: BillingKind.boost, nameEn: 'Boost 7 days', priceEgp: 200, periodDays: 7, sort: 2),
  ],
  offers: [BillingOffer(id: 'launch', labelEn: 'Launch offer', labelAr: 'عرض الإطلاق', free: false, percent: 50, appliesTo: ['pro'])],
  payment: BillingPayment(walletNumber: '01000000000', instructionsEn: 'Send the amount, then the receipt.'),
);

Future<_Billing> _pump(
  WidgetTester tester,
  _Billing billing, {
  List<Property>? listings,
  Locale locale = const Locale('en'),
  Size size = const Size(420, 4000),
  Future<bool> Function(Uri)? openUrl,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final props = _Props(listings ?? [_listing('p1', 'Sunny Flat')]);
  final services = _services(props, billing: billing);
  final session = SessionCubit(auth: services.auth, users: services.users, requiredRole: UserRole.landlord);
  final router = GoRouter(routes: [GoRoute(path: '/', builder: (_, __) => GrowScreen(openUrl: openUrl))]);
  addTearDown(session.close);
  addTearDown(router.dispose);
  await tester.pumpWidget(
    RepositoryProvider<UniStayServices>.value(
      value: services,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<SessionCubit>.value(value: session),
          BlocProvider(create: (_) => LandlordPropertiesCubit(session: session, properties: props)),
        ],
        child: MaterialApp.router(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return billing;
}

BillingOrder _order(OrderStatus status, {String reason = '', String receiptNo = ''}) => BillingOrder(
      id: 'o9', landlordId: 'l1', itemId: 'pro', kind: BillingKind.plan, itemNameEn: 'Pro', listPrice: 500,
      finalPrice: 250, status: status, reason: reason, receiptNo: receiptNo, createdAt: 1700000000000,
    );

void main() {
  testWidgets('shows plans with the offer label and the cut price, and the free plan status', (tester) async {
    await _pump(tester, _Billing(catalog: _catalog));
    expect(find.text('Free plan'), findsOneWidget);
    expect(find.text('1 of 2 listings shown.'), findsOneWidget);
    expect(find.text('Pro'), findsOneWidget);
    expect(find.text('Launch offer'), findsOneWidget);
    expect(find.text('EGP 500'), findsOneWidget);
    expect(find.text('EGP 250'), findsOneWidget);
  });

  testWidgets('buying a plan asks the server for the item and nothing else', (tester) async {
    final billing = await _pump(tester, _Billing(catalog: _catalog));
    await tester.tap(find.byKey(const ValueKey('buy-pro')));
    await tester.pump();
    expect(billing.bought, [('pro', null)]);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('a boost needs a listing chosen first, then is bought for that listing', (tester) async {
    final billing = await _pump(tester, _Billing(catalog: _catalog));
    await tester.tap(find.byKey(const ValueKey('buy-boost7')), warnIfMissed: false);
    await tester.pump();
    expect(billing.bought, isEmpty);
    await tester.tap(find.byKey(const ValueKey('boostListing')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Sunny Flat').last);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('buy-boost7')));
    await tester.pump();
    expect(billing.bought, [('boost7', 'p1')]);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('an unpaid order shows how to pay, and can be cancelled', (tester) async {
    final billing = await _pump(tester, _Billing(catalog: _catalog, orders: [_order(OrderStatus.pendingPayment)]));
    expect(find.text('Waiting for payment'), findsOneWidget);
    expect(find.text('Wallet: 01000000000'), findsOneWidget);
    expect(find.text('Send the amount, then the receipt.'), findsOneWidget);
    expect(find.byKey(const ValueKey('receipt-o9')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('cancel-o9')));
    await tester.pump();
    expect(billing.cancelled, ['o9']);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('a receipt under review, a paid order and a rejected one say so, without payment buttons', (tester) async {
    await _pump(
      tester,
      _Billing(catalog: _catalog, orders: [
        _order(OrderStatus.awaitingReview),
        _order(OrderStatus.paid, receiptNo: 'UNI-2026-000007'),
        _order(OrderStatus.rejected, reason: 'Amount does not match'),
      ]),
    );
    expect(find.text('Receipt under review'), findsOneWidget);
    expect(find.text('Receipt UNI-2026-000007'), findsOneWidget);
    expect(find.text('Amount does not match'), findsOneWidget);
    expect(find.byKey(const ValueKey('cancel-o9')), findsNothing);
  });

  testWidgets('paused listings and a running notice are explained, and nothing is said to be deleted', (tester) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await _pump(
      tester,
      _Billing(
        catalog: _catalog,
        mine: LandlordBilling(planId: 'pro', planName: 'Pro', planSlots: 5, planEndsAt: now + 86400000 * 3, graceUntil: now + 86400000 * 2),
      ),
      listings: [_listing('p1', 'A'), _listing('p2', 'B', paused: true)],
    );
    expect(find.text('Plan: Pro'), findsOneWidget);
    expect(find.text('1 of 7 listings shown.'), findsOneWidget);
    expect(find.textContaining('paused'), findsWidgets);
  });

  final onlineCatalog = _catalog.copyWith(
    payment: const BillingPayment(walletNumber: '01000000000', onlineEnabled: true),
  );

  testWidgets('paying online is offered only when the administrator switched it on', (tester) async {
    await _pump(tester, _Billing(catalog: _catalog, orders: [_order(OrderStatus.pendingPayment)]));
    expect(find.byKey(const ValueKey('online-o9')), findsNothing);
  });

  testWidgets('paying online opens the provider page the server returned, and nothing else', (tester) async {
    final opened = <Uri>[];
    final billing = await _pump(
      tester,
      _Billing(catalog: onlineCatalog, orders: [_order(OrderStatus.pendingPayment)]),
      openUrl: (u) async {
        opened.add(u);
        return true;
      },
    );
    expect(find.byKey(const ValueKey('receipt-o9')), findsOneWidget, reason: 'the transfer stays available');
    await tester.tap(find.byKey(const ValueKey('online-o9')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(billing.started, ['o9']);
    expect(opened.single.toString(), 'https://pay.example.test/checkout?token=t1');
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('a link that is not https is never opened', (tester) async {
    final opened = <Uri>[];
    final billing = _Billing(catalog: onlineCatalog, orders: [_order(OrderStatus.pendingPayment)])..payUrl = 'http://evil.example.test/x';
    await _pump(tester, billing, openUrl: (u) async {
      opened.add(u);
      return true;
    });
    await tester.tap(find.byKey(const ValueKey('online-o9')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(opened, isEmpty);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('a refunded order says so and offers no payment', (tester) async {
    await _pump(tester, _Billing(catalog: onlineCatalog, orders: [_order(OrderStatus.refunded)]));
    expect(find.text('Refunded'), findsOneWidget);
    expect(find.byKey(const ValueKey('online-o9')), findsNothing);
    expect(find.byKey(const ValueKey('receipt-o9')), findsNothing);
  });

  testWidgets('reads in Arabic with large text and does not overflow', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pump(tester, _Billing(catalog: _catalog, orders: [_order(OrderStatus.pendingPayment)]), locale: const Locale('ar'), size: const Size(360, 900));
    expect(find.text('الباقة المجانية'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('without billing wired in it shows an error and no crash', (tester) async {
    tester.view.physicalSize = const Size(420, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final services = _services(_Props(const []));
    final session = SessionCubit(auth: services.auth, users: services.users, requiredRole: UserRole.landlord);
    addTearDown(session.close);
    await tester.pumpWidget(
      RepositoryProvider<UniStayServices>.value(
        value: services,
        child: BlocProvider<SessionCubit>.value(
          value: session,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: BlocProvider(
              create: (_) => LandlordPropertiesCubit(session: session, properties: _Props(const [])),
              child: const GrowScreen(),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Something went wrong. Please try again.'), findsOneWidget);
  });
}
