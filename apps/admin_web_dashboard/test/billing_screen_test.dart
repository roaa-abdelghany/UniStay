// The Money section of the dashboard: the receipt queue, pricing and offers, revenue and gifts.
import 'dart:async';

import 'package:admin_web_dashboard/screens/billing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

class _Billing implements BillingRepository {
  _Billing({this.catalog = const BillingCatalog(), this.orders = const []});

  BillingCatalog catalog;
  final List<BillingOrder> orders;
  final approved = <String>[];
  final rejected = <(String, String)>[];
  final refunded = <(String, String)>[];
  var receiptLookups = 0;
  PaymentCheck check = const PaymentCheck();
  final granted = <Map<String, String?>>[];
  BillingCatalog? saved;
  OrderStatus? lastFilter;
  Object? saveError;

  @override
  Stream<BillingCatalog> watchCatalog() => Stream.value(catalog);
  @override
  Stream<List<BillingOrder>> watchAllOrders({OrderStatus? status}) {
    lastFilter = status;
    return Stream.value([
      for (final o in orders)
        if (status == null || o.status == status) o
    ]);
  }

  @override
  Future<void> approveOrder(String orderId) async => approved.add(orderId);
  @override
  Future<void> rejectOrder(String orderId, String reason) async =>
      rejected.add((orderId, reason));
  @override
  Future<void> grant(
          {required String landlordId,
          required String itemId,
          String? propertyId,
          required String note}) async =>
      granted.add({
        'landlord': landlordId,
        'item': itemId,
        'property': propertyId,
        'note': note
      });
  @override
  Future<void> saveCatalog(BillingCatalog c) async {
    if (saveError != null) throw saveError!;
    saved = c;
  }

  @override
  Future<String> startOnlinePayment(String orderId) async =>
      'https://pay.example.test/$orderId';
  @override
  Future<bool> refundOrder(String orderId, String reason) async {
    refunded.add((orderId, reason));
    return false;
  }

  @override
  Future<PaymentCheck> paymentCheck({int days = 30}) async => check;
  @override
  Future<String> receiptUrl(String path) async {
    receiptLookups++;
    return 'https://example.test/r.jpg';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Fake {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _A extends _Fake implements AuthRepository {}

class _U extends _Fake implements UserRepository {}

class _P extends _Fake implements PropertyRepository {}

class _Rv extends _Fake implements ReviewRepository {}

class _B extends _Fake implements BookingRepository {}

class _C extends _Fake implements ChatRepository {}

class _N extends _Fake implements NotificationRepository {}

class _Rp extends _Fake implements ReportRepository {}

class _Ad extends _Fake implements AdminRepository {}

class _D extends _Fake implements DeviceRepository {}

class _Ps extends _Fake implements PushGateway {}

BillingOrder _order(String id, OrderStatus status,
        {int paid = 250,
        int paidAt = 0,
        String receipt = 'receipts/l1/a.jpg'}) =>
    BillingOrder(
      id: id,
      landlordId: 'l1',
      itemId: 'pro',
      kind: BillingKind.plan,
      itemNameEn: 'Pro',
      listPrice: 500,
      finalPrice: paid,
      status: status,
      receiptPath: receipt,
      createdAt: 1700000000000,
      paidAt: paidAt,
    );

Future<_Billing> _pump(WidgetTester tester, _Billing billing,
    {Locale locale = const Locale('en')}) async {
  tester.view.physicalSize = const Size(1200, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final services = UniStayServices(
    auth: _A(),
    users: _U(),
    properties: _P(),
    reviews: _Rv(),
    bookings: _B(),
    chat: _C(),
    notifications: _N(),
    reports: _Rp(),
    admin: _Ad(),
    devices: _D(),
    push: _Ps(),
    billing: billing,
  );
  await tester.pumpWidget(MaterialApp(
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: BillingScreen(services: services, adminId: 'admin1')),
  ));
  await tester.pump(const Duration(milliseconds: 200));
  return billing;
}

Future<void> _tab(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(Tab, label));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
      'the queue shows receipts to review, and approving calls the server',
      (tester) async {
    final b = await _pump(
        tester,
        _Billing(orders: [
          _order('o1', OrderStatus.awaitingReview),
          _order('o2', OrderStatus.paid)
        ]));
    expect(find.byKey(const ValueKey('order-o1')), findsOneWidget);
    expect(find.byKey(const ValueKey('order-o2')), findsNothing);
    expect(find.byKey(const ValueKey('view-o1')), findsOneWidget);
    expect(find.text('Receipt image · Coming soon'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const ValueKey('view-o1')))
          .onPressed,
      isNull,
    );
    expect(b.receiptLookups, 0);
    await tester.tap(find.byKey(const ValueKey('approve-o1')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(b.approved, ['o1']);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('rejecting asks for a reason and sends it', (tester) async {
    final b = await _pump(
        tester, _Billing(orders: [_order('o1', OrderStatus.awaitingReview)]));
    await tester.tap(find.byKey(const ValueKey('reject-o1')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(
        find.byKey(const ValueKey('rejectReason')), 'Amount does not match');
    await tester.tap(find.byKey(const ValueKey('rejectOk')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(b.rejected, [('o1', 'Amount does not match')]);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('cancelling the reason dialog rejects nothing', (tester) async {
    final b = await _pump(
        tester, _Billing(orders: [_order('o1', OrderStatus.awaitingReview)]));
    await tester.tap(find.byKey(const ValueKey('reject-o1')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(b.rejected, isEmpty);
  });

  testWidgets('the filter chips change which orders are asked for',
      (tester) async {
    final b = await _pump(
        tester,
        _Billing(orders: [
          _order('o1', OrderStatus.awaitingReview),
          _order('o2', OrderStatus.paid)
        ]));
    await tester.tap(find.byKey(const ValueKey('filter-paid')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(b.lastFilter, OrderStatus.paid);
    expect(find.byKey(const ValueKey('order-o2')), findsOneWidget);
    expect(find.byKey(const ValueKey('approve-o2')), findsNothing);
  });

  testWidgets(
      'the pricing tab edits the free tier, adds a plan and an offer, and saves one catalog',
      (tester) async {
    final b = await _pump(tester, _Billing());
    await _tab(tester, 'Pricing & offers');
    expect(
        tester
            .widget<InkWell>(find.descendant(
                of: find.byKey(const ValueKey('saveCatalog')),
                matching: find.byType(InkWell)))
            .onTap,
        isNull);

    await tester.tap(find.byKey(const ValueKey('freeTier')));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('freeListings')), '2');

    await tester.tap(find.byKey(const ValueKey('addItem')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byKey(const ValueKey('itemId')), 'pro');
    await tester.enterText(find.byKey(const ValueKey('itemNameEn')), 'Pro');
    await tester.enterText(find.byKey(const ValueKey('itemPrice')), '500');
    await tester.enterText(find.byKey(const ValueKey('itemDays')), '30');
    await tester.enterText(find.byKey(const ValueKey('itemSlots')), '5');
    await tester.tap(find.byKey(const ValueKey('itemOk')));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byKey(const ValueKey('addOffer')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byKey(const ValueKey('offerId')), 'launch');
    await tester.enterText(
        find.byKey(const ValueKey('offerLabelEn')), 'Launch offer');
    await tester.enterText(find.byKey(const ValueKey('offerPercent')), '30');
    await tester.tap(find.byKey(const ValueKey('offerOk')));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.enterText(find.byKey(const ValueKey('wallet')), '01000000000');
    await tester.ensureVisible(find.byKey(const ValueKey('saveCatalog')));
    await tester.tap(find.byKey(const ValueKey('saveCatalog')));
    await tester.pump(const Duration(milliseconds: 300));

    final saved = b.saved!;
    expect(saved.freeTierOn, isTrue);
    expect(saved.freeListings, 2);
    expect(saved.items.single.id, 'pro');
    expect(saved.items.single.priceEgp, 500);
    expect(saved.items.single.listingSlots, 5);
    expect(saved.offers.single.percent, 30);
    expect(saved.payment.walletNumber, '01000000000');
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('a wrong item is refused in the dialog before anything is saved',
      (tester) async {
    final b = await _pump(tester, _Billing());
    await _tab(tester, 'Pricing & offers');
    await tester.tap(find.byKey(const ValueKey('addItem')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byKey(const ValueKey('itemId')), 'Bad Id');
    await tester.tap(find.byKey(const ValueKey('itemOk')));
    await tester.pump();
    expect(find.textContaining('a-z, 0-9'), findsOneWidget);
    expect(b.saved, isNull);
  });

  testWidgets('the server refusal is shown to the administrator',
      (tester) async {
    final b = _Billing(catalog: const BillingCatalog(freeTierOn: false))
      ..saveError =
          const AppFailure('Item "x": the price is a whole number of pounds.');
    await _pump(tester, b);
    await _tab(tester, 'Pricing & offers');
    await tester.tap(find.byKey(const ValueKey('freeTier')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const ValueKey('saveCatalog')));
    await tester.tap(find.byKey(const ValueKey('saveCatalog')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('whole number of pounds'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets(
      'revenue adds the paid orders by period and lists what offers gave up',
      (tester) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await _pump(
      tester,
      _Billing(orders: [
        _order('a', OrderStatus.paid, paid: 300, paidAt: now - 1000),
        _order('b', OrderStatus.paid, paid: 200, paidAt: now - 3 * 86400000),
        _order('c', OrderStatus.paid, paid: 0, paidAt: now - 1000),
      ]),
    );
    await _tab(tester, 'Revenue');
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('rev-today')),
            matching: find.text('EGP 300')),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('rev-7')),
            matching: find.text('EGP 500')),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('rev-gift')),
            matching: find.text('EGP 1,000')),
        findsOneWidget);
  });

  testWidgets(
      'a gift needs a landlord, an item and a note, then reaches the server',
      (tester) async {
    final b = await _pump(
      tester,
      _Billing(
          catalog: const BillingCatalog(items: [
        BillingItem(
            id: 'pro',
            kind: BillingKind.plan,
            nameEn: 'Pro',
            priceEgp: 500,
            periodDays: 30)
      ])),
    );
    await _tab(tester, 'Gift');
    expect(
        tester
            .widget<InkWell>(find.descendant(
                of: find.byKey(const ValueKey('giftSend')),
                matching: find.byType(InkWell)))
            .onTap,
        isNull);
    await tester.enterText(find.byKey(const ValueKey('giftLandlord')), 'l9');
    await tester.tap(find.byKey(const ValueKey('giftItem')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Pro (plan)').last);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(
        find.byKey(const ValueKey('giftNote')), 'Launch partner');
    await tester.tap(find.byKey(const ValueKey('giftSend')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(b.granted, [
      {
        'landlord': 'l9',
        'item': 'pro',
        'property': null,
        'note': 'Launch partner'
      }
    ]);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('a paid order can be refunded with a reason; a free one cannot',
      (tester) async {
    final b = await _pump(
        tester,
        _Billing(orders: [
          _order('o1', OrderStatus.paid, paid: 250),
          _order('o2', OrderStatus.paid, paid: 0)
        ]));
    await tester.tap(find.byKey(const ValueKey('filter-paid')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('refund-o2')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('refund-o1')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(
        find.byKey(const ValueKey('refundReason')), 'Listing was wrong');
    await tester.tap(find.byKey(const ValueKey('refundOk')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(b.refunded, [('o1', 'Listing was wrong')]);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('Paymob stays off and cannot be enabled', (tester) async {
    final b = await _pump(
      tester,
      _Billing(
          catalog: const BillingCatalog(
        freeTierOn: true,
        payment: BillingPayment(onlineEnabled: true),
      )),
    );
    await _tab(tester, 'Pricing & offers');
    await tester.ensureVisible(find.byKey(const ValueKey('onlineSwitch')));
    final switchTile = tester
        .widget<SwitchListTile>(find.byKey(const ValueKey('onlineSwitch')));
    expect(switchTile.value, isFalse);
    expect(switchTile.onChanged, isNull);
    await tester.ensureVisible(find.byKey(const ValueKey('freeListings')));
    await tester.enterText(find.byKey(const ValueKey('freeListings')), '2');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const ValueKey('saveCatalog')));
    expect(
      tester
          .widget<InkWell>(find.descendant(
              of: find.byKey(const ValueKey('saveCatalog')),
              matching: find.byType(InkWell)))
          .onTap,
      isNotNull,
    );
    await tester.tap(find.byKey(const ValueKey('saveCatalog')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(b.saved!.payment.onlineEnabled, isFalse);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets(
      'the payment check lists what does not add up, or says all is well',
      (tester) async {
    final b = _Billing()
      ..check = const PaymentCheck(
        matched: 4,
        paidEgp: 1200,
        issues: [
          PaymentIssue(
              orderId: 'o9',
              what: 'unpaid',
              amountEgp: 500,
              transactionId: 't9')
        ],
      );
    await _pump(tester, b);
    await _tab(tester, 'Revenue');
    await tester.ensureVisible(find.byKey(const ValueKey('checkPayments')));
    await tester.tap(find.byKey(const ValueKey('checkPayments')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Money taken, order not paid · EGP 500'), findsOneWidget);
    expect(find.textContaining('o9'), findsOneWidget);
    expect(find.byKey(const ValueKey('checkClean')), findsNothing);
    b.check = const PaymentCheck(matched: 2, paidEgp: 400);
    await tester.tap(find.byKey(const ValueKey('checkPayments')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('checkClean')), findsOneWidget);
  });

  testWidgets('reads in Arabic', (tester) async {
    await _pump(tester, _Billing(), locale: const Locale('ar'));
    expect(find.text('الطلبات'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
