'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const b = require('../lib/billing');

const item = (over = {}) => ({
  id: 'boost7', kind: 'boost', nameEn: 'Boost 7 days', nameAr: '', priceEgp: 200, periodDays: 7, ...over,
});
const offer = (over = {}) => ({
  id: 'o1', labelEn: 'Launch', labelAr: '', mode: 'percentOff', percent: 50, appliesTo: [], startsAt: 0, endsAt: 0,
  active: true, ...over,
});
const NOW = Date.UTC(2026, 11, 20);

test('a price with no offer is the list price', () => {
  assert.deepEqual(b.priceItem(item(), [], NOW), {
    listPrice: 200, offerId: '', offerLabelEn: '', offerLabelAr: '', finalPrice: 200,
  });
});

test('a percentage offer takes that share off, rounded in the landlord favour', () => {
  assert.equal(b.priceItem(item({ priceEgp: 199 }), [offer({ percent: 33 })], NOW).finalPrice, 199 - 65);
  assert.equal(b.priceItem(item(), [offer({ percent: 50 })], NOW).finalPrice, 100);
  assert.equal(b.priceItem(item(), [offer({ percent: 100 })], NOW).finalPrice, 0);
});

test('a free offer makes the price 0 and carries its label', () => {
  const p = b.priceItem(item(), [offer({ mode: 'free', labelEn: 'Free week' })], NOW);
  assert.equal(p.finalPrice, 0);
  assert.equal(p.offerLabelEn, 'Free week');
});

test('of overlapping offers the one that takes most off wins; a tie goes to the earlier', () => {
  const offers = [offer({ id: 'a', percent: 10 }), offer({ id: 'b', percent: 40 }), offer({ id: 'c', percent: 40 })];
  const p = b.priceItem(item(), offers, NOW);
  assert.equal(p.offerId, 'b');
  assert.equal(p.finalPrice, 120);
});

test('offers do not stack', () => {
  const p = b.priceItem(item(), [offer({ id: 'a', percent: 50 }), offer({ id: 'b', percent: 50 })], NOW);
  assert.equal(p.finalPrice, 100);
});

test('an offer outside its dates, switched off or for other items does not apply', () => {
  const run = (o) => b.priceItem(item(), [o], NOW).finalPrice;
  assert.equal(run(offer({ startsAt: NOW + 1 })), 200);
  assert.equal(run(offer({ endsAt: NOW })), 200);
  assert.equal(run(offer({ endsAt: NOW + 1 })), 100);
  assert.equal(run(offer({ active: false })), 200);
  assert.equal(run(offer({ appliesTo: ['plan-pro'] })), 200);
  assert.equal(run(offer({ appliesTo: ['boost7'] })), 100);
});

test('an item priced 0 stays 0 and takes no offer', () => {
  assert.deepEqual(b.priceItem(item({ priceEgp: 0 }), [offer()], NOW).offerId, '');
});

test('only an active item can be found', () => {
  const catalog = { items: [item(), item({ id: 'old', active: false })] };
  assert.ok(b.findItem(catalog, 'boost7'));
  assert.equal(b.findItem(catalog, 'old'), undefined);
  assert.equal(b.findItem(catalog, 'nope'), undefined);
});

test('an order moves only forward', () => {
  assert.ok(b.canMove('pending_payment', 'awaiting_review'));
  assert.ok(b.canMove('awaiting_review', 'paid'));
  assert.ok(b.canMove('awaiting_review', 'rejected'));
  assert.ok(b.canMove('pending_payment', 'cancelled'));
  for (const from of ['rejected', 'cancelled', 'refunded']) {
    for (const to of ['pending_payment', 'awaiting_review', 'paid', 'rejected', 'cancelled', 'refunded']) {
      assert.equal(b.canMove(from, to), false, `${from} -> ${to}`);
    }
  }
  assert.equal(b.canMove('awaiting_review', 'cancelled'), false);
  assert.equal(b.canMove('weird', 'paid'), false);
});

test('listings are not limited while the free tier is off', () => {
  assert.equal(b.allowedListings(b.EMPTY_CATALOG, null, NOW), Infinity);
});

test('with the free tier on, the free listings plus those of a running plan are allowed', () => {
  const catalog = { ...b.EMPTY_CATALOG, freeTier: { enabled: true, freeListings: 3 } };
  assert.equal(b.allowedListings(catalog, null, NOW), 3);
  assert.equal(b.allowedListings(catalog, { planId: 'p', planSlots: 10, planEndsAt: NOW + 1 }, NOW), 13);
  assert.equal(b.allowedListings(catalog, { planId: 'p', planSlots: 10, planEndsAt: NOW }, NOW), 3);
});

const order = (over = {}) => ({
  itemId: 'plan-pro', itemNameEn: 'Pro', listingSlots: 10, photoLimit: 20, videoAllowed: true, periodDays: 30, ...over,
});

test('a plan starts now, and renewing it extends from its end', () => {
  const first = b.afterPlanPaid(null, order(), NOW);
  assert.equal(first.planEndsAt, NOW + 30 * b.DAY);
  const later = NOW + 10 * b.DAY;
  const renewed = b.afterPlanPaid(first, order(), later);
  assert.equal(renewed.planEndsAt, NOW + 60 * b.DAY);
});

test('a different plan starts now and does not carry the old days', () => {
  const first = b.afterPlanPaid(null, order(), NOW);
  const other = b.afterPlanPaid(first, order({ itemId: 'plan-max', listingSlots: 50 }), NOW + 5 * b.DAY);
  assert.equal(other.planEndsAt, NOW + 35 * b.DAY);
  assert.equal(other.planSlots, 50);
});

test('an expired plan renews from now', () => {
  const first = b.afterPlanPaid(null, order(), NOW);
  const much = NOW + 100 * b.DAY;
  assert.equal(b.afterPlanPaid(first, order(), much).planEndsAt, much + 30 * b.DAY);
});

test('boosts stack: a second one starts when the first ends', () => {
  assert.equal(b.boostEnd(0, 7, NOW), NOW + 7 * b.DAY);
  assert.equal(b.boostEnd(NOW + 3 * b.DAY, 7, NOW), NOW + 10 * b.DAY);
  assert.equal(b.boostEnd(NOW - 1, 7, NOW), NOW + 7 * b.DAY);
});

test('the newest listings are the extras, paused ones do not count', () => {
  const ls = [
    { id: 'a', createdAt: 1 }, { id: 'b', createdAt: 2 }, { id: 'c', createdAt: 3 }, { id: 'd', createdAt: 4, paused: true },
  ];
  assert.deepEqual(b.extrasOf(ls, 2).map((l) => l.id), ['c']);
  assert.deepEqual(b.extrasOf(ls, 3), []);
  assert.deepEqual(b.extrasOf(ls, Infinity), []);
});

test('paused listings come back oldest first, as far as there is room', () => {
  const ls = [
    { id: 'a', createdAt: 1 }, { id: 'b', createdAt: 2, paused: true }, { id: 'c', createdAt: 3, paused: true },
  ];
  assert.deepEqual(b.roomFor(ls, 2).map((l) => l.id), ['b']);
  assert.deepEqual(b.roomFor(ls, 3).map((l) => l.id), ['b', 'c']);
  assert.deepEqual(b.roomFor(ls, 1), []);
  assert.deepEqual(b.roomFor(ls, Infinity).map((l) => l.id), ['b', 'c']);
});

const goodCatalog = () => ({
  items: [
    { id: 'plan-pro', kind: 'plan', nameEn: 'Pro', priceEgp: 300, periodDays: 30, listingSlots: 10, photoLimit: 20, videoAllowed: true },
    { id: 'boost7', kind: 'boost', nameEn: 'Boost', priceEgp: 100, periodDays: 7 },
  ],
  freeTier: { enabled: true, freeListings: 2 },
  offers: [{ id: 'launch', labelEn: 'Launch', mode: 'percentOff', percent: 20, appliesTo: ['boost7'] }],
  payment: { walletNumber: '0100', instructionsEn: 'Send to the wallet' },
});

test('a good catalog is accepted and cleaned', () => {
  const c = b.validateCatalog({ ...goodCatalog(), junk: 1 });
  assert.equal(c.items.length, 2);
  assert.equal(c.items[1].listingSlots, 0);
  assert.equal(c.offers[0].endsAt, 0);
  assert.equal(c.currency, 'EGP');
  assert.equal('junk' in c, false);
});

test('a bad catalog is refused with a reason', () => {
  const refuse = (change) => {
    const c = goodCatalog();
    change(c);
    assert.throws(() => b.validateCatalog(c), { code: 'invalid-argument' });
  };
  refuse((c) => { c.items[0].priceEgp = -1; });
  refuse((c) => { c.items[0].priceEgp = 1.5; });
  refuse((c) => { c.items[0].priceEgp = '100'; });
  refuse((c) => { c.items[0].periodDays = 0; });
  refuse((c) => { c.items[0].kind = 'gift'; });
  refuse((c) => { c.items[0].id = 'Has Space'; });
  refuse((c) => { c.items[1].id = 'plan-pro'; });
  refuse((c) => { c.items[0].nameEn = ''; });
  refuse((c) => { c.items[0].nameEn = 'x'.repeat(61); });
  refuse((c) => { c.items[0].listingSlots = 501; });
  refuse((c) => { c.freeTier.freeListings = -1; });
  refuse((c) => { c.offers[0].percent = 0; });
  refuse((c) => { c.offers[0].percent = 101; });
  refuse((c) => { c.offers[0].mode = 'bogo'; });
  refuse((c) => { c.offers[0].appliesTo = ['ghost']; });
  refuse((c) => { c.offers[0].startsAt = 200; c.offers[0].endsAt = 100; });
  refuse((c) => { c.offers.push({ ...c.offers[0] }); });
  refuse((c) => { c.items = new Array(31).fill(0).map((_, i) => ({ ...goodCatalog().items[1], id: `b${i}` })); });
  refuse((c) => { c.payment.walletNumber = 'x'.repeat(41); });
  assert.throws(() => b.validateCatalog(null), { code: 'invalid-argument' });
});

test('a free offer needs no percent', () => {
  const c = goodCatalog();
  c.offers[0] = { id: 'free', labelEn: 'Free', mode: 'free' };
  assert.equal(b.validateCatalog(c).offers[0].percent, 100);
});

test('a paid order can be refunded, once, and nothing moves out of refunded', () => {
  assert.ok(b.canMove('paid', 'refunded'));
  assert.equal(b.canMove('paid', 'cancelled'), false);
  assert.equal(b.canMove('pending_payment', 'refunded'), false);
});

test('a refund takes back the days that order added, never below now', () => {
  const plan = { itemKind: 'plan', periodDays: 30 };
  assert.equal(b.afterRefund(plan, { planEndsAt: NOW + 45 * b.DAY }, NOW).planEndsAt, NOW + 15 * b.DAY);
  assert.equal(b.afterRefund(plan, { planEndsAt: NOW + 10 * b.DAY }, NOW).planEndsAt, NOW);
  const boost = { itemKind: 'boost', periodDays: 7 };
  assert.equal(b.afterRefund(boost, { featuredUntil: NOW + 10 * b.DAY }, NOW).featuredUntil, NOW + 3 * b.DAY);
  assert.equal(b.afterRefund(boost, {}, NOW).featuredUntil, NOW);
});

test('payment instructions carry the online switch, off unless set', () => {
  assert.equal(b.validateCatalog(goodCatalog()).payment.onlineEnabled, false);
  assert.equal(b.validateCatalog({ ...goodCatalog(), payment: { onlineEnabled: true } }).payment.onlineEnabled, true);
});

const pay = (over) => ({ orderId: 'o1', transactionId: '1', amountCents: 20000, success: true, ...over });
const ord = (over) => ({ id: 'o1', status: 'paid', finalPrice: 200, ...over });

test('reconciliation: a paid order with its payment matches', () => {
  const r = b.reconcile([ord()], [pay()]);
  assert.deepEqual([r.matched, r.paidEgp, r.unpaidPayments, r.missingPayments, r.amountMismatches], [1, 200, [], [], []]);
});

test('reconciliation: money taken for an order that is not paid is reported', () => {
  const r = b.reconcile([ord({ status: 'cancelled' })], [pay(), pay({ orderId: 'ghost', transactionId: '2' })]);
  assert.deepEqual(r.unpaidPayments.map((x) => [x.orderId, x.orderStatus]), [['o1', 'cancelled'], ['ghost', 'unknown']]);
  assert.equal(r.matched, 0);
});

test('reconciliation: a paid order with no payment, and a different amount, are reported', () => {
  assert.deepEqual(b.reconcile([ord()], []).missingPayments, [{ orderId: 'o1', amountEgp: 200 }]);
  const r = b.reconcile([ord()], [pay({ amountCents: 15000 })]);
  assert.deepEqual(r.amountMismatches.map((x) => [x.orderEgp, x.paidEgp]), [[200, 150]]);
  assert.equal(r.matched, 0);
});

test('reconciliation: failed payments and refunds are not money in; a refunded order still matches its payment', () => {
  assert.equal(b.reconcile([], [pay({ success: false })]).unpaidPayments.length, 0);
  assert.equal(b.reconcile([], [pay({ refund: true })]).unpaidPayments.length, 0);
  assert.equal(b.reconcile([ord({ status: 'refunded' })], [pay()]).matched, 1);
});
