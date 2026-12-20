// The Cloud Functions' rules (functions/lib/billing.js) and their port (src/billing/rules.ts) must agree on
// everything, for as long as both exist. Every case runs through both and the results are compared.
import * as ts from '../src/billing/rules';

// eslint-disable-next-line @typescript-eslint/no-require-imports
const js = require('../../functions/lib/billing');

const DAY = 86400000;
const NOW = Date.UTC(2026, 11, 20);

const items = [
  { id: 'boost7', kind: 'boost', nameEn: 'Boost 7', nameAr: 'تمييز', priceEgp: 200, periodDays: 7 },
  { id: 'pro', kind: 'plan', nameEn: 'Pro', priceEgp: 500, periodDays: 30, listingSlots: 5, photoLimit: 20, videoAllowed: true },
  { id: 'free', kind: 'boost', nameEn: 'Free', priceEgp: 0, periodDays: 1 },
];
const catalog = {
  items,
  freeTier: { enabled: true, freeListings: 2 },
  offers: [
    { id: 'half', labelEn: 'Half', mode: 'percentOff', percent: 50, appliesTo: ['pro'], startsAt: NOW - DAY, endsAt: NOW + DAY },
    { id: 'launch', labelEn: 'Launch', mode: 'percentOff', percent: 33 },
    { id: 'gift', labelEn: 'Gift', mode: 'free', appliesTo: ['boost7'], startsAt: NOW + DAY },
  ],
  payment: { walletNumber: '0100', onlineEnabled: true },
};

const outcome = (fn: () => unknown) => {
  try {
    return { ok: fn() };
  } catch (e: any) {
    return { error: [e.code, e.message] };
  }
};

describe('rules parity: Cloud Functions vs API', () => {
  it('validates the same catalogs the same way, with the same words', () => {
    const cases: unknown[] = [
      catalog, {}, null, 'x', { items: 'x' },
      { items: [{ ...items[0], id: 'Bad Id' }] },
      { items: [items[0], items[0]] },
      { items: [{ ...items[0], priceEgp: -1 }] },
      { items: [{ ...items[0], priceEgp: 1.5 }] },
      { items: [{ ...items[0], periodDays: 0 }] },
      { items: [{ ...items[1], listingSlots: 501 }] },
      { items: [{ ...items[0], kind: 'gold' }] },
      { items: [{ ...items[0], nameEn: '' }] },
      { items, freeTier: { enabled: true, freeListings: -1 } },
      { items, offers: [{ id: 'o', labelEn: 'x', mode: 'percentOff', percent: 0 }] },
      { items, offers: [{ id: 'o', labelEn: 'x', mode: 'free', appliesTo: ['nope'] }] },
      { items, offers: [{ id: 'o', labelEn: 'x', mode: 'free', startsAt: 10, endsAt: 5 }] },
      { items, payment: { walletNumber: 'x'.repeat(41) } },
      { items, payment: { onlineEnabled: 'yes' } },
    ];
    for (const c of cases) expect(outcome(() => ts.validateCatalog(c))).toEqual(outcome(() => js.validateCatalog(c)));
  });

  it('prices every item the same at many moments, offers on or off', () => {
    const clean = js.validateCatalog(catalog);
    for (const t of [NOW - 3 * DAY, NOW - DAY, NOW, NOW + DAY - 1, NOW + DAY, NOW + 5 * DAY]) {
      for (const item of clean.items) expect(ts.priceItem(item, clean.offers, t)).toEqual(js.priceItem(item, clean.offers, t));
    }
  });

  it('moves orders the same way', () => {
    const states = ['pending_payment', 'awaiting_review', 'paid', 'rejected', 'cancelled', 'refunded', 'nope'];
    for (const a of states) for (const b of states) expect(ts.canMove(a, b)).toBe(js.canMove(a, b));
  });

  it('works out plans, boosts, refunds and allowances the same', () => {
    const order = { itemId: 'pro', itemNameEn: 'Pro', listingSlots: 5, photoLimit: 20, videoAllowed: true, periodDays: 30, itemKind: 'plan' };
    const states = [undefined, {}, { planId: 'pro', planEndsAt: NOW + 10 * DAY, planSlots: 5 }, { planId: 'other', planEndsAt: NOW + 10 * DAY }, { planId: 'pro', planEndsAt: NOW - 1 }];
    const clean = js.validateCatalog(catalog);
    for (const s of states) {
      expect(ts.afterPlanPaid(s, order, NOW)).toEqual(js.afterPlanPaid(s, order, NOW));
      expect(ts.planRuns(s, NOW)).toBe(js.planRuns(s, NOW));
      expect(ts.allowedListings(clean, s, NOW)).toBe(js.allowedListings(clean, s, NOW));
      expect(ts.afterRefund(order, s ?? {}, NOW)).toEqual(js.afterRefund(order, s ?? {}, NOW));
    }
    for (const until of [0, NOW - 1, NOW + 3 * DAY]) {
      expect(ts.boostEnd(until, 7, NOW)).toBe(js.boostEnd(until, 7, NOW));
      expect(ts.afterRefund({ itemKind: 'boost', periodDays: 7 }, { featuredUntil: until }, NOW)).toEqual(js.afterRefund({ itemKind: 'boost', periodDays: 7 }, { featuredUntil: until }, NOW));
    }
    const listings = [{ id: 'a', createdAt: 3 }, { id: 'b', createdAt: 1 }, { id: 'c', createdAt: 2, paused: true }, { id: 'd', createdAt: 1, paused: true }];
    for (const allowed of [0, 1, 2, 5, Infinity]) {
      expect(ts.extrasOf(listings, allowed)).toEqual(js.extrasOf(listings, allowed));
      expect(ts.roomFor(listings, allowed)).toEqual(js.roomFor(listings, allowed));
    }
  });

  it('reconciles payments the same', () => {
    const orders = [
      { id: 'o1', status: 'paid', finalPrice: 200 }, { id: 'o2', status: 'paid', finalPrice: 100 },
      { id: 'o3', status: 'cancelled', finalPrice: 50 }, { id: 'o4', status: 'refunded', finalPrice: 70 },
    ];
    const payments = [
      { orderId: 'o1', transactionId: '1', amountCents: 20000, success: true },
      { orderId: 'o3', transactionId: '2', amountCents: 5000, success: true },
      { orderId: 'o4', transactionId: '3', amountCents: 6000, success: true },
      { orderId: 'ghost', transactionId: '4', amountCents: 100, success: true },
      { orderId: 'o2', transactionId: '5', amountCents: 100, success: false },
    ];
    expect(ts.reconcile(orders, payments)).toEqual(js.reconcile(orders, payments));
  });
});
