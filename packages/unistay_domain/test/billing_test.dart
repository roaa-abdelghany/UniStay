import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

const _pro = BillingItem(id: 'pro', kind: BillingKind.plan, nameEn: 'Pro', priceEgp: 500, periodDays: 30, listingSlots: 5);
const _boost = BillingItem(id: 'b7', kind: BillingKind.boost, nameEn: 'Boost', priceEgp: 200, periodDays: 7);
const _day = 86400000;

BillingOrder _order(String item, int list, int paid, int paidAt, {OrderStatus status = OrderStatus.paid}) => BillingOrder(
      id: '$item$paidAt', landlordId: 'l', itemId: item, kind: BillingKind.plan, itemNameEn: item, listPrice: list,
      finalPrice: paid, status: status, createdAt: paidAt, paidAt: paidAt,
    );

void main() {
  _spreadTests();
  _paymentTests();
  group('BillingCatalog.priceOf', () {
    BillingOffer offer(String id, {bool free = false, int percent = 50, List<String> items = const [], int from = 0, int to = 0, bool active = true}) =>
        BillingOffer(id: id, labelEn: id, free: free, percent: percent, appliesTo: items, startsAt: from, endsAt: to, active: active);
    BillingCatalog with_(List<BillingOffer> offers) => BillingCatalog(items: const [_pro, _boost], offers: offers);

    test('no offer: the list price', () {
      final p = with_(const []).priceOf(_pro, 1);
      expect([p.listPrice, p.finalPrice, p.offer, p.isFree], [500, 500, null, false]);
    });

    test('a percentage offer rounds the cut down, so the landlord never pays more than the share', () {
      expect(with_([offer('a', percent: 33)]).priceOf(const BillingItem(id: 'x', kind: BillingKind.boost, nameEn: 'x', priceEgp: 199, periodDays: 1), 1).finalPrice, 199 - 65);
    });

    test('a free offer is free and labelled', () {
      final p = with_([offer('free', free: true)]).priceOf(_pro, 1);
      expect(p.isFree, isTrue);
      expect(p.offer?.id, 'free');
    });

    test('the best offer wins, offers do not stack, and a tie goes to the earlier one', () {
      final p = with_([offer('a', percent: 10), offer('b', percent: 40), offer('c', percent: 40)]).priceOf(_pro, 1);
      expect([p.offer?.id, p.finalPrice], ['b', 300]);
    });

    test('dates, switch and item list decide whether an offer runs', () {
      int price(BillingOffer o) => with_([o]).priceOf(_pro, 1000).finalPrice;
      expect(price(offer('a', from: 1001)), 500);
      expect(price(offer('a', to: 1000)), 500);
      expect(price(offer('a', to: 1001)), 250);
      expect(price(offer('a', active: false)), 500);
      expect(price(offer('a', items: ['b7'])), 500);
      expect(price(offer('a', items: ['pro'])), 250);
    });
  });

  group('BillingCatalog maps', () {
    test('round trips through the map the server takes', () {
      const catalog = BillingCatalog(
        items: [_pro, _boost],
        freeTierOn: true,
        freeListings: 2,
        offers: [BillingOffer(id: 'o', labelEn: 'Launch', labelAr: 'إطلاق', free: false, percent: 20, appliesTo: ['pro'], endsAt: 99)],
        payment: BillingPayment(walletNumber: '0100', instructionsEn: 'Pay'),
      );
      final back = BillingCatalog.fromMap(catalog.toMap());
      expect(back.items.map((i) => i.id), ['pro', 'b7']);
      expect(back.items.first.listingSlots, 5);
      expect([back.freeTierOn, back.freeListings], [true, 2]);
      expect(back.offers.single.percent, 20);
      expect(back.offers.single.labelAr, 'إطلاق');
      expect(back.payment.walletNumber, '0100');
    });

    test('a missing or odd catalog is an empty one', () {
      expect(BillingCatalog.fromMap(null).items, isEmpty);
      expect(BillingCatalog.fromMap({'items': 'x', 'offers': 5, 'freeTier': 3}).items, isEmpty);
    });

    test('only active items are for sale, in the order set', () {
      const c = BillingCatalog(items: [
        BillingItem(id: 'b', kind: BillingKind.plan, nameEn: 'B', priceEgp: 1, periodDays: 1, sort: 2),
        BillingItem(id: 'a', kind: BillingKind.plan, nameEn: 'A', priceEgp: 1, periodDays: 1, sort: 1),
        BillingItem(id: 'x', kind: BillingKind.plan, nameEn: 'X', priceEgp: 1, periodDays: 1, active: false),
      ]);
      expect(c.plans.map((i) => i.id), ['a', 'b']);
    });
  });

  group('LandlordBilling.allowed', () {
    const on = BillingCatalog(freeTierOn: true, freeListings: 2);
    test('no limit while the free tier is off', () {
      expect(const LandlordBilling().allowed(const BillingCatalog(), 1), isNull);
    });
    test('the free listings plus a running plan', () {
      expect(const LandlordBilling().allowed(on, 1), 2);
      expect(const LandlordBilling(planId: 'p', planSlots: 5, planEndsAt: 10).allowed(on, 1), 7);
      expect(const LandlordBilling(planId: 'p', planSlots: 5, planEndsAt: 10).allowed(on, 10), 2);
    });
  });

  group('revenueOf', () {
    final now = 100 * _day;

    test('counts only paid orders, by period', () {
      final r = revenueOf([
        _order('pro', 500, 500, now - 1000),
        _order('b7', 200, 200, now - 3 * _day),
        _order('pro', 500, 500, now - 20 * _day),
        _order('pro', 500, 500, now - 40 * _day),
        _order('pro', 500, 500, now - 1000, status: OrderStatus.rejected),
        _order('pro', 500, 500, now - 1000, status: OrderStatus.awaitingReview),
      ], now);
      expect([r.today, r.last7Days, r.last30Days, r.paidOrders], [500, 700, 1200, 4]);
    });

    test('splits by item, biggest first, and counts what offers and gifts gave up', () {
      final r = revenueOf([
        _order('pro', 500, 250, now - 1),
        _order('b7', 200, 200, now - 1),
        _order('pro', 500, 0, now - 1),
      ], now);
      expect(r.byItem.map((e) => (e.key, e.value)), [('pro', 250), ('b7', 200)]);
      expect(r.givenAway, 250 + 500);
      expect(r.paidOrders, 2);
    });

    test('nothing at all is zero', () {
      final r = revenueOf(const [], now);
      expect([r.today, r.last30Days, r.paidOrders, r.givenAway], [0, 0, 0, 0]);
    });
  });
}

void _spreadTests() {
  Property p(String id, {bool featured = false}) => Property(
        id: id, title: id, address: '', area: '', university: 'u', distanceKm: 1, monthlyRent: 1, deposit: 0,
        additionalCosts: '', type: PropertyType.privateRoom, gender: GenderPref.any, furnished: true, rooms: 1,
        availableBeds: 1, availability: AvailabilityStatus.available, featured: featured, rating: 0, reviewCount: 0,
        views: 0, favoritesCount: 0, description: '', rules: const [], amenities: const [], photos: const [],
        landlordId: 'l', landlordName: 'l', landlordPhone: '', nearbyServices: const [], createdAt: 0,
      );

  group('spreadFeatured', () {
    test('no featured listing: the list is unchanged', () {
      final l = [p('a'), p('b')];
      expect(spreadFeatured(l).map((x) => x.id), ['a', 'b']);
    });

    test('one featured listing goes to the top', () {
      expect(spreadFeatured([p('a'), p('b', featured: true), p('c')]).map((x) => x.id), ['b', 'a', 'c']);
    });

    test('at most one featured listing in every four, the rest keep their order', () {
      final l = [for (var i = 0; i < 6; i++) p('f$i', featured: true), for (var i = 0; i < 9; i++) p('n$i')];
      final out = spreadFeatured(l).map((x) => x.id).toList();
      expect(out.take(9), ['f0', 'n0', 'n1', 'n2', 'f1', 'n3', 'n4', 'n5', 'f2']);
      for (var start = 0; start + 4 <= 12; start += 4) {
        expect(out.skip(start).take(4).where((id) => id.startsWith('f')).length, lessThanOrEqualTo(1));
      }
      expect(out.length, 15);
      expect(out.toSet().length, 15);
    });

    test('when only featured listings are left they fill the end', () {
      final out = spreadFeatured([p('f0', featured: true), p('f1', featured: true), p('f2', featured: true), p('n0')]).map((x) => x.id);
      expect(out, ['f0', 'n0', 'f1', 'f2']);
    });
  });
}

void _paymentTests() {
  group('online payment', () {
    test('the switch is off unless set, and survives a save', () {
      expect(const BillingPayment().onlineEnabled, isFalse);
      expect(BillingPayment.fromMap({'onlineEnabled': true}).onlineEnabled, isTrue);
      expect(BillingPayment.fromMap(const BillingPayment(onlineEnabled: true).toMap()).onlineEnabled, isTrue);
      expect(BillingPayment.fromMap('junk').onlineEnabled, isFalse);
    });

    test('refunded is a status of its own, and not open', () {
      expect(OrderStatus.of('refunded'), OrderStatus.refunded);
      expect(OrderStatus.refunded.isOpen, isFalse);
    });

    test('the payment check reads the server report into one list of things to look at', () {
      final r = PaymentCheck.fromMap({
        'days': 30, 'orders': 5, 'payments': 6, 'matched': 4, 'paidEgp': 900, 'truncated': false,
        'unpaidPayments': [{'orderId': 'a', 'paidEgp': 200, 'transactionId': 't1', 'orderStatus': 'cancelled'}],
        'missingPayments': [{'orderId': 'b', 'amountEgp': 300}],
        'amountMismatches': [{'orderId': 'c', 'orderEgp': 200, 'paidEgp': 150, 'transactionId': 't3'}],
        'flagged': [{'orderId': 'd', 'flag': 'already_paid', 'amountEgp': 200, 'transactionId': 't4'}],
      });
      expect(r.matched, 4);
      expect(r.paidEgp, 900);
      expect(r.clean, isFalse);
      expect(r.issues.map((i) => '${i.orderId}:${i.what}:${i.amountEgp}'), ['a:unpaid:200', 'b:missing:300', 'c:amount:150', 'd:already_paid:200']);
    });

    test('an empty or odd report is a clean check', () {
      expect(PaymentCheck.fromMap(const {}).clean, isTrue);
      expect(PaymentCheck.fromMap({'unpaidPayments': 'x', 'flagged': [1, null]}).clean, isTrue);
    });
  });
}
