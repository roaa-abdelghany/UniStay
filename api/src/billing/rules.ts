// PORTED from functions/lib/billing.js. The Cloud Functions are the source of truth until Phase 5 retires them:
// change the rules there first, then here. test/parity.spec.ts runs both with the same cases and fails on any
// difference, so the two cannot drift apart silently.
//
// Landlord billing: the catalog, prices, offers and entitlements as pure functions (no database),
// so that every rule is unit-tested. The callables that use them are in ./billing-calls.js.
//
// Money is whole Egyptian pounds. A price is always worked out here, on the server, from the
// catalog and the offers running now; the apps never send one.

import { HttpsError } from '../common/errors';

export const DAY = 24 * 60 * 60 * 1000;
const KINDS = ['plan', 'boost'];
const OFFER_MODES = ['free', 'percentOff'];
const MAX_ITEMS = 30;
const MAX_OFFERS = 30;
const MAX_PRICE = 1_000_000;
const MAX_DAYS = 3650;
const MAX_SLOTS = 500;
export const GRACE_DAYS = 7;

const bad = (msg) => new HttpsError('invalid-argument', msg);
const isInt = (v, min, max) => Number.isInteger(v) && v >= min && v <= max;
const isId = (v) => typeof v === 'string' && /^[a-z0-9][a-z0-9_-]{0,39}$/.test(v);
const text = (v, max, what, { required = true } = {}) => {
  if (v === undefined || v === null || v === '') {
    if (required) throw bad(`${what} is required.`);
    return '';
  }
  if (typeof v !== 'string' || v.length > max) throw bad(`${what} must be text of up to ${max} characters.`);
  return v.trim();
};

/** What a catalog is before an administrator has saved one: nothing for sale, no slot limit. */
export const EMPTY_CATALOG = Object.freeze({
  items: [],
  freeTier: { enabled: false, freeListings: 3 },
  offers: [],
  payment: { instructionsEn: '', instructionsAr: '', walletNumber: '', instapayHandle: '', onlineEnabled: false },
  currency: 'EGP',
});

/**
 * Checks a catalog an administrator sent and returns the clean copy to store. Unknown fields are
 * dropped, numbers must be whole and in range, ids unique, and every offer must name known items.
 */
export function validateCatalog(input) {
  if (!input || typeof input !== 'object') throw bad('Send the catalog.');
  const rawItems = input.items ?? [];
  if (!Array.isArray(rawItems) || rawItems.length > MAX_ITEMS) throw bad(`At most ${MAX_ITEMS} items.`);
  const seen = new Set();
  const items = rawItems.map((it, i) => {
    if (!it || typeof it !== 'object') throw bad(`Item ${i + 1} is not valid.`);
    if (!isId(it.id)) throw bad(`Item ${i + 1}: the id uses a-z, 0-9, - and _ (up to 40).`);
    if (seen.has(it.id)) throw bad(`Item id "${it.id}" is used twice.`);
    seen.add(it.id);
    if (!KINDS.includes(it.kind)) throw bad(`Item "${it.id}": kind is plan or boost.`);
    if (!isInt(it.priceEgp, 0, MAX_PRICE)) throw bad(`Item "${it.id}": the price is a whole number of pounds.`);
    if (!isInt(it.periodDays, 1, MAX_DAYS)) throw bad(`Item "${it.id}": days is a whole number from 1 to ${MAX_DAYS}.`);
    const item = {
      id: it.id,
      kind: it.kind,
      nameEn: text(it.nameEn, 60, `Item "${it.id}": English name`),
      nameAr: text(it.nameAr, 60, `Item "${it.id}": Arabic name`, { required: false }),
      priceEgp: it.priceEgp,
      periodDays: it.periodDays,
      listingSlots: 0,
      photoLimit: 0,
      videoAllowed: false,
      active: it.active !== false,
      sort: isInt(it.sort, 0, 1000) ? it.sort : i,
    };
    if (it.kind === 'plan') {
      if (!isInt(it.listingSlots ?? 0, 0, MAX_SLOTS)) throw bad(`Item "${it.id}": slots is a whole number up to ${MAX_SLOTS}.`);
      if (!isInt(it.photoLimit ?? 0, 0, 50)) throw bad(`Item "${it.id}": the photo limit is up to 50.`);
      item.listingSlots = it.listingSlots ?? 0;
      item.photoLimit = it.photoLimit ?? 0;
      item.videoAllowed = it.videoAllowed === true;
    }
    return item;
  });

  const freeIn = input.freeTier ?? EMPTY_CATALOG.freeTier;
  if (!isInt(freeIn.freeListings, 0, MAX_SLOTS)) throw bad(`Free listings is a whole number up to ${MAX_SLOTS}.`);
  const freeTier = { enabled: freeIn.enabled === true, freeListings: freeIn.freeListings };

  const rawOffers = input.offers ?? [];
  if (!Array.isArray(rawOffers) || rawOffers.length > MAX_OFFERS) throw bad(`At most ${MAX_OFFERS} offers.`);
  const offerIds = new Set();
  const offers = rawOffers.map((o, i) => {
    if (!o || typeof o !== 'object') throw bad(`Offer ${i + 1} is not valid.`);
    if (!isId(o.id)) throw bad(`Offer ${i + 1}: the id uses a-z, 0-9, - and _ (up to 40).`);
    if (offerIds.has(o.id)) throw bad(`Offer id "${o.id}" is used twice.`);
    offerIds.add(o.id);
    if (!OFFER_MODES.includes(o.mode)) throw bad(`Offer "${o.id}": mode is free or percentOff.`);
    const percent = o.mode === 'percentOff' ? o.percent : 100;
    if (!isInt(percent, 1, 100)) throw bad(`Offer "${o.id}": percent is a whole number from 1 to 100.`);
    const applies = o.appliesTo ?? [];
    if (!Array.isArray(applies) || applies.length > MAX_ITEMS) throw bad(`Offer "${o.id}": appliesTo is a list of item ids.`);
    for (const id of applies) if (!seen.has(id)) throw bad(`Offer "${o.id}" names an unknown item "${id}".`);
    const startsAt = o.startsAt ?? 0;
    const endsAt = o.endsAt ?? 0;
    if (!isInt(startsAt, 0, 4102444800000) || !isInt(endsAt, 0, 4102444800000)) throw bad(`Offer "${o.id}": dates are in milliseconds.`);
    if (endsAt && startsAt && endsAt <= startsAt) throw bad(`Offer "${o.id}" must end after it starts.`);
    return {
      id: o.id,
      labelEn: text(o.labelEn, 40, `Offer "${o.id}": English label`),
      labelAr: text(o.labelAr, 40, `Offer "${o.id}": Arabic label`, { required: false }),
      mode: o.mode,
      percent,
      appliesTo: [...new Set(applies)],
      startsAt,
      endsAt,
      active: o.active !== false,
    };
  });

  const pay = input.payment ?? {};
  const payment = {
    instructionsEn: text(pay.instructionsEn, 600, 'Payment instructions (English)', { required: false }),
    instructionsAr: text(pay.instructionsAr, 600, 'Payment instructions (Arabic)', { required: false }),
    walletNumber: text(pay.walletNumber, 40, 'Wallet number', { required: false }),
    instapayHandle: text(pay.instapayHandle, 80, 'InstaPay handle', { required: false }),
    onlineEnabled: pay.onlineEnabled === true,
  };
  return { items, freeTier, offers, payment, currency: 'EGP' };
}

/** Whether an offer is running at `now` for the item. */
export const offerRuns = (offer, itemId, now) =>
  offer.active !== false
  && (offer.appliesTo.length === 0 || offer.appliesTo.includes(itemId))
  && (!offer.startsAt || offer.startsAt <= now)
  && (!offer.endsAt || now < offer.endsAt);

/** What an offer takes off a price, in whole pounds (rounded to the landlord's favour). */
export const discountOf = (offer, listPrice) =>
  offer.mode === 'free' ? listPrice : Math.min(listPrice, Math.floor((listPrice * offer.percent) / 100));

/**
 * The price of an item now: the list price, the best running offer (the one that takes most off;
 * the earlier in the list wins a tie) and the final price, 0 allowed.
 */
export function priceItem(item, offers, now) {
  const listPrice = item.priceEgp;
  let best: { offer: any; off: number } | null = null;
  for (const offer of offers) {
    if (!offerRuns(offer, item.id, now)) continue;
    const off = discountOf(offer, listPrice);
    if (off > 0 && (!best || off > best.off)) best = { offer, off };
  }
  return {
    listPrice,
    offerId: best ? best.offer.id : '',
    offerLabelEn: best ? best.offer.labelEn : '',
    offerLabelAr: best ? best.offer.labelAr : '',
    finalPrice: listPrice - (best ? best.off : 0),
  };
}

/** The item with this id that is for sale. */
export const findItem = (catalog, id) => catalog.items.find((i) => i.id === id && i.active !== false);

/** The moves an order may make, and nothing else. */
export const NEXT = {
  pending_payment: ['awaiting_review', 'cancelled', 'paid'],
  awaiting_review: ['paid', 'rejected'],
  paid: ['refunded'],
  rejected: [],
  cancelled: [],
  refunded: [],
};
export const canMove = (from, to) => (NEXT[from] ?? []).includes(to);

/** Whether the landlord's plan is running at `now`. */
export const planRuns = (billing, now) => !!billing?.planId && Number(billing.planEndsAt) > now;

/**
 * How many listings a landlord may keep showing: Infinity while the free tier is off (nothing is
 * limited), else the free ones plus those of the plan that is running.
 */
export function allowedListings(catalog, billing, now) {
  if (!catalog.freeTier.enabled) return Infinity;
  return catalog.freeTier.freeListings + (planRuns(billing, now) ? Number(billing.planSlots) || 0 : 0);
}

/** Where a new period starts: from the end of the one still running, else now. */
export const periodStart = (endsAt, now) => (Number(endsAt) > now ? Number(endsAt) : now);

/**
 * The billing record after a plan order is paid. Renewing the same plan extends it from its end;
 * a different plan starts now (the old one's remaining days are not carried over).
 */
export function afterPlanPaid(billing, order, now) {
  const same = planRuns(billing, now) && billing.planId === order.itemId;
  const start = same ? Number(billing.planEndsAt) : now;
  return {
    planId: order.itemId,
    planName: order.itemNameEn,
    planSlots: order.listingSlots,
    planPhotoLimit: order.photoLimit,
    planVideo: order.videoAllowed === true,
    planEndsAt: start + order.periodDays * DAY,
    planNoticeSent: 0,
  };
}

/** The end of a boost bought now for a listing already boosted until `featuredUntil`. */
export const boostEnd = (featuredUntil, days, now) => periodStart(featuredUntil, now) + days * DAY;

/**
 * Which listings (oldest first, ids) are over the allowance: the newest ones beyond `allowed`.
 * Listings already paused do not count towards the allowance.
 */
export function extrasOf(listings, allowed) {
  const live = listings.filter((l) => !l.paused).sort((a, b) => a.createdAt - b.createdAt || (a.id < b.id ? -1 : 1));
  return Number.isFinite(allowed) ? live.slice(allowed) : [];
}

/**
 * Paused listings that fit in the allowance again, oldest first, as many as there is room for.
 */
export function roomFor(listings, allowed) {
  const live = listings.filter((l) => !l.paused).length;
  const paused = listings.filter((l) => l.paused).sort((a, b) => a.createdAt - b.createdAt || (a.id < b.id ? -1 : 1));
  const room = Number.isFinite(allowed) ? Math.max(0, allowed - live) : paused.length;
  return paused.slice(0, room);
}

/**
 * What a refund takes back. A plan loses the days that order added (never below now); a boost loses its days from
 * the listing's featured end. Returns { planEndsAt } or { featuredUntil } for the new ends.
 */
export function afterRefund(order, current, now) {
  const cut = order.periodDays * DAY;
  if (order.itemKind === 'plan') return { planEndsAt: Math.max(now, (Number(current.planEndsAt) || 0) - cut) };
  return { featuredUntil: Math.max(now, (Number(current.featuredUntil) || 0) - cut) };
}

/**
 * Compares what Paymob told us (`payments`, one per transaction callback) with the orders paid through it, over one
 * window. Both are lists of plain objects. Returns what does not add up, for a person to look at:
 *   unpaidPayments: money taken but no paid order (the order was cancelled, rejected or never settled)
 *   missingPayments: an order marked paid through Paymob with no successful payment recorded
 *   amountMismatches: the payment and the order disagree on the amount
 */
export function reconcile(orders: any[], payments: any[]) {
  const okPayments = payments.filter((p) => p.success && !p.refund);
  const byOrder = new Map(okPayments.map((p) => [p.orderId, p]));
  const orderById = new Map(orders.map((o) => [o.id, o]));
  const report: any = { matched: 0, unpaidPayments: [], missingPayments: [], amountMismatches: [], paidEgp: 0 };
  for (const o of orders) {
    if (o.status !== 'paid' && o.status !== 'refunded') continue;
    const p = byOrder.get(o.id);
    if (!p) {
      report.missingPayments.push({ orderId: o.id, amountEgp: o.finalPrice });
    } else if (p.amountCents !== o.finalPrice * 100) {
      report.amountMismatches.push({ orderId: o.id, orderEgp: o.finalPrice, paidEgp: p.amountCents / 100, transactionId: p.transactionId });
    } else {
      report.matched += 1;
      report.paidEgp += o.finalPrice;
    }
  }
  for (const p of okPayments) {
    const o = orderById.get(p.orderId);
    if (!o || (o.status !== 'paid' && o.status !== 'refunded')) {
      report.unpaidPayments.push({ orderId: p.orderId, paidEgp: p.amountCents / 100, transactionId: p.transactionId, orderStatus: o ? o.status : 'unknown' });
    }
  }
  return report;
}
