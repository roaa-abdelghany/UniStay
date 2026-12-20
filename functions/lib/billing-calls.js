'use strict';

// The callables and the daily job behind landlord billing. Each takes its dependencies (`db`, the
// clock, the notice sender, the file store) so that the tests run it against the emulator or a fake.
//
// The apps never write the billing collections (the rules refuse it). Prices come from the catalog
// stored in billingCatalog/config, worked out here (./billing.js). An order moves only forward and
// is settled in one transaction, so approving twice grants once.

const { HttpsError } = require('firebase-functions/v2/https');
const { FieldValue } = require('firebase-admin/firestore');
const b = require('./billing');

const OPEN = ['pending_payment', 'awaiting_review'];
const MAX_OPEN_ORDERS = 5;
const RECEIPT_KEEP_MS = 90 * b.DAY;
const NOTICE_DAYS = [7, 1];
const PAGE = 400;

const denied = (msg = 'Not allowed.') => new HttpsError('permission-denied', msg);
const invalid = (msg) => new HttpsError('invalid-argument', msg);
const isDocId = (v) => typeof v === 'string' && /^[A-Za-z0-9_-]{1,128}$/.test(v);

async function requireUser(uid) {
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.');
}

async function requireAdmin(db, uid) {
  await requireUser(uid);
  if (!(await db.doc(`admins/${uid}`).get()).exists) throw denied('Only administrators can do this.');
}

async function requireLandlord(db, uid) {
  await requireUser(uid);
  const [profile, suspension] = await Promise.all([db.doc(`users/${uid}`).get(), db.doc(`suspensions/${uid}`).get()]);
  if (profile.get('role') !== 'landlord') throw denied('Only landlords can buy.');
  if (suspension.exists) throw denied('This account is suspended.');
}

/** The catalog as stored; an empty one when none was saved. */
async function readCatalog(db) {
  const snap = await db.doc('billingCatalog/config').get();
  return snap.exists ? { ...b.EMPTY_CATALOG, ...snap.data() } : b.EMPTY_CATALOG;
}

function logAction(tx, db, { adminId, action, targetId, summary, now }) {
  tx.set(db.collection('adminLog').doc(), { adminId, action, targetId, summary: String(summary).slice(0, 300), createdAt: now });
}

const yearOf = (now) => new Date(now).getUTCFullYear();

/**
 * Settles an order as paid inside one transaction: the order, the receipt number, the plan or the
 * boost. Settling an order that is already paid changes nothing. Returns { order, already }.
 */
async function settleOrder(db, orderId, { now, by, provider, log }) {
  const orderRef = db.doc(`orders/${orderId}`);
  const result = await db.runTransaction(async (tx) => {
    const snap = await tx.get(orderRef);
    if (!snap.exists) throw new HttpsError('not-found', 'No such order.');
    const order = snap.data();
    if (order.status === 'paid') return { order: { id: orderId, ...order }, already: true };
    if (!b.canMove(order.status, 'paid')) throw new HttpsError('failed-precondition', `The order is ${order.status}.`);
    const counterRef = db.doc('counters/orders');
    const billingRef = db.doc(`landlordBilling/${order.landlordId}`);
    const propertyRef = order.propertyId ? db.doc(`properties/${order.propertyId}`) : null;
    const [counter, billing, property] = await Promise.all([
      tx.get(counterRef), tx.get(billingRef), propertyRef ? tx.get(propertyRef) : Promise.resolve(null),
    ]);
    if (order.itemKind === 'boost' && (!property.exists || property.get('landlordId') !== order.landlordId)) {
      throw new HttpsError('failed-precondition', 'The listing is gone.');
    }
    const n = (counter.get('n') || 0) + 1;
    const receiptNo = `UNI-${yearOf(now)}-${String(n).padStart(6, '0')}`;
    tx.set(counterRef, { n });
    if (order.itemKind === 'plan') {
      tx.set(billingRef, b.afterPlanPaid(billing.data(), order, now), { merge: true });
    } else {
      const until = b.boostEnd(Number(property.get('featuredUntil')) || 0, order.periodDays, now);
      tx.update(propertyRef, { featured: true, featuredUntil: until });
      tx.set(db.doc(`promotions/${orderId}`), {
        propertyId: order.propertyId, landlordId: order.landlordId, orderId, startsAt: now, endsAt: until, status: 'active',
      });
    }
    const patch = {
      status: 'paid', receiptNo, paidAt: now, updatedAt: now, provider: provider || order.provider,
      decision: { by: by || '', at: now, result: 'paid' },
      receiptDeleteAt: order.receiptPath ? now + RECEIPT_KEEP_MS : 0,
    };
    tx.update(orderRef, patch);
    if (log) logAction(tx, db, { ...log, now });
    return { order: { id: orderId, ...order, ...patch }, already: false };
  });
  return result;
}

/** `createOrder`: data { itemId, propertyId? }. The price is the server's. */
async function createOrder({ db, now = Date.now, tell }, { uid, data }) {
  await requireLandlord(db, uid);
  const itemId = data?.itemId;
  if (typeof itemId !== 'string') throw invalid('Choose what to buy.');
  const catalog = await readCatalog(db);
  const item = b.findItem(catalog, itemId);
  if (!item) throw new HttpsError('not-found', 'This is not for sale.');
  let propertyId = '';
  if (item.kind === 'boost') {
    propertyId = data?.propertyId;
    if (!isDocId(propertyId)) throw invalid('Choose the listing to boost.');
    const listing = await db.doc(`properties/${propertyId}`).get();
    if (!listing.exists || listing.get('landlordId') !== uid) throw denied('Choose one of your own listings.');
    if (listing.get('hidden') === true || listing.get('paused') === true) {
      throw new HttpsError('failed-precondition', 'This listing is not shown to students, so it cannot be boosted.');
    }
  }
  const t = now();
  const open = await db.collection('orders').where('landlordId', '==', uid).where('status', 'in', OPEN).get();
  const same = open.docs.find((d) => d.get('itemId') === itemId && (d.get('propertyId') || '') === propertyId);
  if (same) return summary(same.id, same.data());
  if (open.size >= MAX_OPEN_ORDERS) {
    throw new HttpsError('resource-exhausted', 'Finish or cancel your open orders first.');
  }
  const price = b.priceItem(item, catalog.offers, t);
  const order = {
    landlordId: uid, itemId, itemKind: item.kind, itemNameEn: item.nameEn, itemNameAr: item.nameAr,
    propertyId, periodDays: item.periodDays, listingSlots: item.listingSlots, photoLimit: item.photoLimit,
    videoAllowed: item.videoAllowed, ...price, currency: 'EGP',
    status: 'pending_payment', provider: price.finalPrice === 0 ? 'free' : 'manual',
    receiptPath: '', receiptNo: '', createdAt: t, updatedAt: t,
  };
  const ref = db.collection('orders').doc();
  await ref.set(order);
  if (price.finalPrice === 0) {
    const settled = await settleOrder(db, ref.id, { now: t, by: 'system', provider: 'free' });
    await afterPaid(db, settled, { now: t, tell });
    return summary(ref.id, settled.order);
  }
  return summary(ref.id, order);
}

const summary = (id, o) => ({
  orderId: id, status: o.status, listPrice: o.listPrice, finalPrice: o.finalPrice, offerId: o.offerId || '',
});

/** After an order is paid: the notice, and the listings a bigger plan lets back in. */
async function afterPaid(db, settled, { now, tell }) {
  if (settled.already) return;
  const o = settled.order;
  if (tell) await tell({ uid: o.landlordId, eventId: `order-paid-${o.id}`, code: 'order_paid', args: { item: o.itemNameEn, receipt: o.receiptNo } });
  if (o.itemKind === 'plan') await reconcileSlots(db, o.landlordId, { now, tell });
}

/** `attachReceipt`: data { orderId, receiptPath }. */
async function attachReceipt({ db, now = Date.now, fileExists }, { uid, data }) {
  await requireLandlord(db, uid);
  const { orderId, receiptPath } = data || {};
  if (!isDocId(orderId)) throw invalid('Name the order.');
  if (typeof receiptPath !== 'string' || receiptPath.length > 300 || receiptPath.includes('..')
    || !new RegExp(`^receipts/${uid}/[A-Za-z0-9._-]{1,120}$`).test(receiptPath)) {
    throw invalid('Upload the receipt picture first.');
  }
  if (fileExists && !(await fileExists(receiptPath))) throw invalid('The receipt file was not found. Upload it again.');
  const ref = db.doc(`orders/${orderId}`);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists || snap.get('landlordId') !== uid) throw denied('Not your order.');
    const status = snap.get('status');
    if (status !== 'pending_payment' && status !== 'awaiting_review') {
      throw new HttpsError('failed-precondition', `The order is ${status}.`);
    }
    tx.update(ref, { receiptPath, status: 'awaiting_review', receiptAt: now(), updatedAt: now() });
  });
  return { status: 'awaiting_review' };
}

/** `cancelOrder`: data { orderId }. Only before a receipt is sent. */
async function cancelOrder({ db, now = Date.now }, { uid, data }) {
  await requireUser(uid);
  const orderId = data?.orderId;
  if (!isDocId(orderId)) throw invalid('Name the order.');
  const ref = db.doc(`orders/${orderId}`);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists || snap.get('landlordId') !== uid) throw denied('Not your order.');
    if (!b.canMove(snap.get('status'), 'cancelled')) throw new HttpsError('failed-precondition', `The order is ${snap.get('status')}.`);
    tx.update(ref, { status: 'cancelled', updatedAt: now() });
  });
  return { status: 'cancelled' };
}

/** `reviewOrder`: data { orderId, decision: 'approve' | 'reject', reason? }. Administrators only. */
async function reviewOrder({ db, now = Date.now, tell }, { uid, data }) {
  await requireAdmin(db, uid);
  const { orderId, decision } = data || {};
  if (!isDocId(orderId)) throw invalid('Name the order.');
  const t = now();
  if (decision === 'approve') {
    const settled = await settleOrder(db, orderId, {
      now: t, by: uid, provider: undefined,
      log: { adminId: uid, action: 'order_approved', targetId: orderId, summary: 'Approved order' },
    });
    await afterPaid(db, settled, { now: t, tell });
    return { status: 'paid', receiptNo: settled.order.receiptNo };
  }
  if (decision !== 'reject') throw invalid('Approve or reject.');
  const reason = typeof data.reason === 'string' ? data.reason.trim() : '';
  if (reason.length < 3 || reason.length > 300) throw invalid('Give a reason of 3 to 300 characters.');
  const ref = db.doc(`orders/${orderId}`);
  const order = await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) throw new HttpsError('not-found', 'No such order.');
    if (!b.canMove(snap.get('status'), 'rejected')) throw new HttpsError('failed-precondition', `The order is ${snap.get('status')}.`);
    tx.update(ref, {
      status: 'rejected', updatedAt: t, decision: { by: uid, at: t, result: 'rejected', reason },
      receiptDeleteAt: snap.get('receiptPath') ? t + RECEIPT_KEEP_MS : 0,
    });
    logAction(tx, db, { adminId: uid, action: 'order_rejected', targetId: orderId, summary: `Rejected: ${reason}`, now: t });
    return snap.data();
  });
  if (tell) await tell({ uid: order.landlordId, eventId: `order-rejected-${orderId}`, code: 'order_rejected', args: { item: order.itemNameEn, reason } });
  return { status: 'rejected' };
}

/** `grantEntitlement`: data { landlordId, itemId, note }. A free grant of a plan or boost. */
async function grantEntitlement({ db, now = Date.now, tell }, { uid, data }) {
  await requireAdmin(db, uid);
  const { landlordId, itemId, propertyId } = data || {};
  const note = typeof data?.note === 'string' ? data.note.trim() : '';
  if (!isDocId(landlordId) || typeof itemId !== 'string') throw invalid('Name the landlord and the item.');
  if (note.length < 3 || note.length > 200) throw invalid('Give a note of 3 to 200 characters.');
  const catalog = await readCatalog(db);
  const item = b.findItem(catalog, itemId);
  if (!item) throw new HttpsError('not-found', 'This is not for sale.');
  const profile = await db.doc(`users/${landlordId}`).get();
  if (profile.get('role') !== 'landlord') throw invalid('That account is not a landlord.');
  if (item.kind === 'boost' && !isDocId(propertyId)) throw invalid('Choose the listing to boost.');
  const t = now();
  const ref = db.collection('orders').doc();
  await ref.set({
    landlordId, itemId, itemKind: item.kind, itemNameEn: item.nameEn, itemNameAr: item.nameAr,
    propertyId: item.kind === 'boost' ? propertyId : '', periodDays: item.periodDays,
    listingSlots: item.listingSlots, photoLimit: item.photoLimit, videoAllowed: item.videoAllowed,
    listPrice: item.priceEgp, offerId: '', offerLabelEn: '', offerLabelAr: '', finalPrice: 0, currency: 'EGP',
    status: 'pending_payment', provider: 'gift', note, receiptPath: '', receiptNo: '', createdAt: t, updatedAt: t,
  });
  const settled = await settleOrder(db, ref.id, {
    now: t, by: uid, provider: 'gift',
    log: { adminId: uid, action: 'entitlement_granted', targetId: ref.id, summary: `Gift ${itemId} to ${landlordId}: ${note}` },
  });
  await afterPaid(db, settled, { now: t, tell });
  return { orderId: ref.id, receiptNo: settled.order.receiptNo };
}

/** `setCatalog`: data is the catalog. Administrators only; validated and logged. */
async function setCatalog({ db, now = Date.now }, { uid, data }) {
  await requireAdmin(db, uid);
  const catalog = b.validateCatalog(data);
  const t = now();
  await db.runTransaction(async (tx) => {
    tx.set(db.doc('billingCatalog/config'), { ...catalog, updatedAt: t, updatedBy: uid });
    logAction(tx, db, { adminId: uid, action: 'catalog_saved', targetId: 'config', summary: `Catalog saved: ${catalog.items.length} items, ${catalog.offers.length} offers`, now: t });
  });
  return { items: catalog.items.length, offers: catalog.offers.length };
}

/**
 * Brings a landlord's listings in line with what they may show: `paused` on the newest listings over the
 * allowance, after a 7 day notice (at once when `immediate`), and the paused ones back as room appears.
 * Never deletes or hides for any other reason. Returns { paused, resumed, noticeSent }.
 */
async function reconcileSlots(db, uid, { now = Date.now(), tell, immediate = false, catalog } = {}) {
  const cat = catalog || (await readCatalog(db));
  const billingRef = db.doc(`landlordBilling/${uid}`);
  const [billingSnap, found] = await Promise.all([
    billingRef.get(), db.collection('properties').where('landlordId', '==', uid).select('createdAt', 'paused', 'pausedReason', 'title').get(),
  ]);
  const billing = billingSnap.data() || {};
  const listings = found.docs.map((d) => ({
    id: d.id, ref: d.ref, createdAt: Number(d.get('createdAt')) || 0, paused: d.get('paused') === true, reason: d.get('pausedReason'),
  }));
  const allowed = b.allowedListings(cat, billing, now);
  const extras = b.extrasOf(listings, allowed);
  const out = { paused: 0, resumed: 0, noticeSent: false };
  if (extras.length === 0) {
    const back = b.roomFor(listings.filter((l) => l.reason === 'slots' || !l.paused), allowed)
      .filter((l) => l.reason === 'slots');
    if (back.length) {
      const batch = db.batch();
      for (const l of back) batch.update(l.ref, { paused: false, pausedReason: FieldValue.delete() });
      await batch.commit();
      out.resumed = back.length;
    }
    if (billing.graceUntil) await billingRef.set({ graceUntil: 0 }, { merge: true });
    return out;
  }
  const due = immediate || (billing.graceUntil && billing.graceUntil <= now);
  if (due) {
    const batch = db.batch();
    for (const l of extras) batch.update(l.ref, { paused: true, pausedReason: 'slots' });
    batch.set(billingRef, { graceUntil: 0 }, { merge: true });
    await batch.commit();
    out.paused = extras.length;
    if (tell) await tell({ uid, eventId: `paused-${uid}-${now}`, code: 'listings_paused', args: { count: String(extras.length) } });
    return out;
  }
  if (!billing.graceUntil) {
    await billingRef.set({ graceUntil: now + b.GRACE_DAYS * b.DAY }, { merge: true });
    out.noticeSent = true;
    if (tell) await tell({ uid, eventId: `over-${uid}-${now}`, code: 'listings_over_limit', args: { count: String(extras.length), days: String(b.GRACE_DAYS) } });
  }
  return out;
}

/** Pages through a query by document id. */
async function* pages(query) {
  let last = null;
  for (;;) {
    const snap = await (last ? query.startAfter(last) : query).limit(PAGE).get();
    if (snap.empty) return;
    yield snap.docs;
    last = snap.docs[snap.docs.length - 1];
    if (snap.size < PAGE) return;
  }
}

/**
 * The daily job: ends boosts, sends plan notices at 7 and 1 days, brings listings in line with the
 * allowance and removes old receipt pictures. Safe to run again at any time.
 */
async function dailyBillingUpkeep({ db, now = Date.now, tell, deleteFile }) {
  const t = now();
  const done = { boostsEnded: 0, notices: 0, landlordsChecked: 0, receiptsRemoved: 0 };
  const catalog = await readCatalog(db);

  for await (const docs of pages(db.collection('properties').where('featuredUntil', '<=', t).orderBy('featuredUntil'))) {
    const batch = db.batch();
    for (const d of docs) batch.update(d.ref, { featured: false, featuredUntil: FieldValue.delete() });
    await batch.commit();
    done.boostsEnded += docs.length;
  }
  for await (const docs of pages(db.collection('promotions').where('status', '==', 'active').where('endsAt', '<=', t).orderBy('endsAt'))) {
    const batch = db.batch();
    for (const d of docs) batch.update(d.ref, { status: 'ended' });
    await batch.commit();
  }

  const soon = await db.collection('landlordBilling').where('planEndsAt', '<=', t + NOTICE_DAYS[0] * b.DAY).get();
  const touched = new Set();
  for (const d of soon.docs) {
    const end = Number(d.get('planEndsAt'));
    touched.add(d.id);
    if (end <= t) continue;
    const left = Math.ceil((end - t) / b.DAY);
    const sent = Number(d.get('planNoticeSent')) || 0;
    const step = left <= NOTICE_DAYS[1] ? NOTICE_DAYS[1] : NOTICE_DAYS[0];
    if (sent === 0 || sent > step) {
      await d.ref.set({ planNoticeSent: step }, { merge: true });
      if (tell) await tell({ uid: d.id, eventId: `plan-expiring-${d.id}-${end}-${step}`, code: 'plan_expiring', args: { plan: d.get('planName') || '', days: String(step) } });
      done.notices += 1;
    }
  }

  if (catalog.freeTier.enabled) {
    const seen = new Set();
    for await (const docs of pages(db.collection('properties').orderBy('landlordId').select('landlordId'))) {
      for (const d of docs) seen.add(d.get('landlordId'));
    }
    for (const id of seen) touched.add(id);
  }
  for (const uid of touched) {
    await reconcileSlots(db, uid, { now: t, tell, catalog });
    done.landlordsChecked += 1;
  }

  if (deleteFile) {
    for await (const docs of pages(db.collection('orders').where('receiptDeleteAt', '<=', t).where('receiptDeleteAt', '>', 0).orderBy('receiptDeleteAt'))) {
      for (const d of docs) {
        await deleteFile(d.get('receiptPath')).catch(() => {});
        await d.ref.update({ receiptPath: '', receiptDeleteAt: 0 });
        done.receiptsRemoved += 1;
      }
    }
  }
  return done;
}

module.exports = {
  createOrder, attachReceipt, cancelOrder, reviewOrder, grantEntitlement, setCatalog, reconcileSlots,
  dailyBillingUpkeep, settleOrder, readCatalog, afterPaid, logAction, OPEN,
};
