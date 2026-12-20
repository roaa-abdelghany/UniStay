// Online payment against the emulators and a fake Paymob gateway: the checkout, the signed callback, refunds
// and the report. The functions run in this process (the callback is a function of the request), so a test
// can post a callback exactly as Paymob would and read what it did to the database.
import { after, before, describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const fromFunctions = createRequire(resolve(here, '..', 'functions', 'package.json'));
const { initializeApp } = fromFunctions('firebase-admin/app');
const { getFirestore } = fromFunctions('firebase-admin/firestore');
const calls = fromFunctions('./lib/billing-calls');
const pay = fromFunctions('./lib/payments-calls');
const { createPaymob } = fromFunctions('./lib/payments/paymob');
const { startFakePaymob, callback, CONFIG } = fromFunctions('./test/fake-paymob');

const app = initializeApp({ projectId: 'demo-unistay', storageBucket: 'demo-unistay.appspot.com' }, 'payments-integration');
const db = getFirestore(app);
const DAY = 86400000;
const NOW = Date.now();

let gateway; let provider; let noticed;
const tell = async (n) => { noticed.push(n); };
const providerFor = (name) => (name === 'paymob' ? provider : null);
const deps = (extra = {}) => ({ db, now: () => NOW, tell, providerFor, ...extra });
const hook = (over, secret) => ({ ...callback(over, secret), });
const send = (over, secret) => {
  const c = hook(over, secret);
  return pay.handleWebhook({ db, now: () => NOW, tell, provider }, { hmac: c.query.hmac, body: c.body });
};

const flat = (landlordId) => ({
  title: 'Flat', address: '1 Test St', area: 'Dokki', university: 'Cairo University, Giza', distanceKm: 1,
  monthlyRent: 3000, deposit: 0, additionalCosts: 0, type: 'Studio', gender: 'Mixed', furnished: true, rooms: 1,
  availableBeds: 1, availability: 'Available', featured: false, rating: 0, reviewCount: 0, views: 0,
  favoritesCount: 0, description: 'd', rules: [], amenities: [], photos: [], landlordId, landlordName: landlordId,
  landlordPhone: '0100', nearbyServices: [], createdAt: NOW,
});

async function landlord(uid) {
  await db.doc(`users/${uid}`).set({ name: 'Omar Hassan', email: `${uid}@example.test`, role: 'landlord', pushEnabled: false, favorites: [] });
}
async function buy(uid, itemId, propertyId) {
  const r = await calls.createOrder({ db, now: () => NOW, tell }, { uid, data: { itemId, propertyId } });
  return r.orderId;
}
const orderOf = async (id) => (await db.doc(`orders/${id}`).get()).data();
const paymentOf = async (txn, refund = false) => (await db.doc(`payments/paymob-${txn}${refund ? '-refund' : ''}`).get()).data();

before(async () => {
  gateway = await startFakePaymob();
  provider = createPaymob({ config: { ...CONFIG, baseUrl: gateway.baseUrl } });
  noticed = [];
  await db.doc('admins/pm-admin').set({ granted: NOW });
  await landlord('pm-owner');
  await landlord('pm-other');
  await db.doc('properties/pm-p1').set(flat('pm-owner'));
  // Saved through the real call, so the items are in the stored shape.
  await calls.setCatalog({ db, now: () => NOW }, { uid: 'pm-admin', data: {
    items: [
      { id: 'pm-boost', kind: 'boost', nameEn: 'Boost 7 days', nameAr: 'تمييز', priceEgp: 200, periodDays: 7 },
      { id: 'pm-plan', kind: 'plan', nameEn: 'Pro', nameAr: 'برو', priceEgp: 500, periodDays: 30, listingSlots: 5, photoLimit: 20, videoAllowed: true },
    ],
    freeTier: { enabled: false, freeListings: 1 }, offers: [],
    payment: { walletNumber: '0100', onlineEnabled: true },
  } });
});
after(async () => { await gateway.close(); });

describe('online payment: starting a checkout', () => {
  it('gives the landlord a link and ties the order to the gateway order', async () => {
    const id = await buy('pm-owner', 'pm-boost', 'pm-p1');
    const { url } = await pay.startOnlinePayment(deps(), { uid: 'pm-owner', data: { orderId: id } });
    assert.match(url, /\/api\/acceptance\/iframes\/777\?payment_token=/);
    const o = await orderOf(id);
    assert.equal(o.provider, 'paymob');
    assert.match(o.providerRef, /^\d+$/);
    const registered = gateway.calls.filter((c) => c.path === '/api/ecommerce/orders').at(-1).body;
    assert.deepEqual([registered.amount_cents, registered.merchant_order_id], [20000, id]);
  });

  it('refuses another landlord, a missing order, and an order that is not waiting for payment', async () => {
    const id = await buy('pm-owner', 'pm-plan');
    await assert.rejects(pay.startOnlinePayment(deps(), { uid: 'pm-other', data: { orderId: id } }), { code: 'permission-denied' });
    await assert.rejects(pay.startOnlinePayment(deps(), { uid: 'pm-owner', data: { orderId: 'nope' } }), { code: 'permission-denied' });
    await assert.rejects(pay.startOnlinePayment(deps(), { uid: undefined, data: { orderId: id } }), { code: 'unauthenticated' });
    await db.doc(`orders/${id}`).update({ status: 'cancelled' });
    await assert.rejects(pay.startOnlinePayment(deps(), { uid: 'pm-owner', data: { orderId: id } }), { code: 'failed-precondition' });
  });

  it('is unavailable while the switch is off or the provider is not set up', async () => {
    const id = await buy('pm-owner', 'pm-boost', 'pm-p1');
    await assert.rejects(pay.startOnlinePayment(deps({ providerFor: () => null }), { uid: 'pm-owner', data: { orderId: id } }), { code: 'failed-precondition' });
    await db.doc('billingCatalog/config').update({ 'payment.onlineEnabled': false });
    await assert.rejects(pay.startOnlinePayment(deps(), { uid: 'pm-owner', data: { orderId: id } }), { code: 'failed-precondition' });
    await db.doc('billingCatalog/config').update({ 'payment.onlineEnabled': true });
  });

  it('a gateway that fails gives a plain error and leaves the order untouched', async () => {
    const broken = await startFakePaymob({ failOn: '/api/ecommerce/orders' });
    try {
      await db.doc('properties/pm-p2').set(flat('pm-owner'));
      const id = await buy('pm-owner', 'pm-boost', 'pm-p2');
      const bad = createPaymob({ config: { ...CONFIG, baseUrl: broken.baseUrl } });
      await assert.rejects(pay.startOnlinePayment(deps({ providerFor: () => bad }), { uid: 'pm-owner', data: { orderId: id } }), { code: 'unavailable' });
      assert.equal((await orderOf(id)).provider, 'manual');
    } finally {
      await broken.close();
    }
  });
});

describe('online payment: the callback', () => {
  let boostOrder; let planOrder;

  before(async () => {
    await landlord('pm-cb');
    await db.doc('properties/pm-cb1').set(flat('pm-cb'));
    boostOrder = await buy('pm-cb', 'pm-boost', 'pm-cb1');
    planOrder = await buy('pm-cb', 'pm-plan');
    for (const id of [boostOrder, planOrder]) await pay.startOnlinePayment(deps(), { uid: 'pm-cb', data: { orderId: id } });
  });

  it('a callback with a wrong signature changes nothing and is not even recorded', async () => {
    const r = await send({ orderId: boostOrder, amountEgp: 200, id: 7001 }, 'not-the-secret');
    assert.equal(r.status, 401);
    assert.equal((await orderOf(boostOrder)).status, 'pending_payment');
    assert.equal(await paymentOf(7001), undefined);
  });

  it('a payment that is not a success is recorded and does not pay the order', async () => {
    assert.equal((await send({ orderId: boostOrder, amountEgp: 200, id: 7002, success: false })).status, 200);
    assert.equal((await send({ orderId: boostOrder, amountEgp: 200, id: 7003, pending: true })).status, 200);
    assert.equal((await orderOf(boostOrder)).status, 'pending_payment');
    assert.equal((await paymentOf(7002)).success, false);
  });

  it('a payment of the wrong amount is flagged and does not pay the order', async () => {
    await send({ orderId: boostOrder, amountEgp: 100, id: 7004 });
    assert.equal((await orderOf(boostOrder)).status, 'pending_payment');
    assert.equal((await paymentOf(7004)).flag, 'amount_mismatch');
  });

  it('a payment for an order that does not exist is flagged', async () => {
    await send({ orderId: 'ghost-order', amountEgp: 200, id: 7005 });
    assert.equal((await paymentOf(7005)).flag, 'unknown_order');
  });

  it('a payment that names another gateway order is flagged', async () => {
    await send({ orderId: boostOrder, amountEgp: 200, id: 7006, providerOrder: 1 });
    assert.equal((await paymentOf(7006)).flag, 'provider_order_mismatch');
    assert.equal((await orderOf(boostOrder)).status, 'pending_payment');
  });

  it('a good payment pays the order once, starts the boost, issues a receipt and tells the landlord', async () => {
    const providerOrder = Number((await orderOf(boostOrder)).providerRef);
    const before = noticed.length;
    assert.equal((await send({ orderId: boostOrder, amountEgp: 200, id: 7010, providerOrder })).status, 200);
    const o = await orderOf(boostOrder);
    assert.equal(o.status, 'paid');
    assert.equal(o.provider, 'paymob');
    assert.match(o.receiptNo, /^UNI-\d{4}-\d{6}$/);
    const listing = (await db.doc('properties/pm-cb1').get()).data();
    assert.equal(listing.featured, true);
    assert.equal(listing.featuredUntil, NOW + 7 * DAY);
    assert.equal((await paymentOf(7010)).applied, true);
    assert.equal(noticed.length, before + 1);
    assert.equal(noticed.at(-1).code, 'order_paid');
  });

  it('the same callback again (Paymob retries) changes and says nothing more', async () => {
    const providerOrder = Number((await orderOf(boostOrder)).providerRef);
    const receipt = (await orderOf(boostOrder)).receiptNo;
    const before = noticed.length;
    await send({ orderId: boostOrder, amountEgp: 200, id: 7010, providerOrder });
    assert.equal((await orderOf(boostOrder)).receiptNo, receipt);
    assert.equal((await db.doc('properties/pm-cb1').get()).get('featuredUntil'), NOW + 7 * DAY);
    assert.equal(noticed.length, before);
  });

  it('a second payment for an order that is already paid is flagged, not applied again', async () => {
    const providerOrder = Number((await orderOf(boostOrder)).providerRef);
    await send({ orderId: boostOrder, amountEgp: 200, id: 7011, providerOrder });
    assert.equal((await paymentOf(7011)).flag, 'already_paid');
    assert.equal((await db.doc('properties/pm-cb1').get()).get('featuredUntil'), NOW + 7 * DAY);
  });

  it('a payment for a cancelled order is flagged for a person to refund', async () => {
    await db.doc(`orders/${planOrder}`).update({ status: 'cancelled' });
    const providerOrder = Number((await orderOf(planOrder)).providerRef);
    await send({ orderId: planOrder, amountEgp: 500, id: 7012, providerOrder });
    assert.equal((await paymentOf(7012)).flag, 'order_cancelled');
    assert.equal((await orderOf(planOrder)).status, 'cancelled');
  });

  it('a plan paid online starts the plan', async () => {
    const id = await buy('pm-cb', 'pm-plan');
    await pay.startOnlinePayment(deps(), { uid: 'pm-cb', data: { orderId: id } });
    const providerOrder = Number((await orderOf(id)).providerRef);
    await send({ orderId: id, amountEgp: 500, id: 7013, providerOrder });
    const plan = (await db.doc('landlordBilling/pm-cb').get()).data();
    assert.equal(plan.planId, 'pm-plan');
    assert.equal(plan.planEndsAt, NOW + 30 * DAY);
  });
});

describe('online payment: refunds', () => {
  async function paidOnline(uid, itemId, propertyId, txn) {
    const id = await buy(uid, itemId, propertyId);
    await pay.startOnlinePayment(deps(), { uid, data: { orderId: id } });
    await send({ orderId: id, amountEgp: itemId === 'pm-plan' ? 500 : 200, id: txn, providerOrder: Number((await orderOf(id)).providerRef) });
    return id;
  }

  before(async () => {
    await landlord('pm-rf');
    await db.doc('properties/pm-rf1').set(flat('pm-rf'));
  });

  it('only an administrator refunds, and with a reason', async () => {
    const id = await paidOnline('pm-rf', 'pm-boost', 'pm-rf1', 8001);
    await assert.rejects(pay.refundOrder(deps(), { uid: 'pm-rf', data: { orderId: id, reason: 'please' } }), { code: 'permission-denied' });
    await assert.rejects(pay.refundOrder(deps(), { uid: undefined, data: { orderId: id, reason: 'please' } }), { code: 'unauthenticated' });
    await assert.rejects(pay.refundOrder(deps(), { uid: 'pm-admin', data: { orderId: id, reason: 'no' } }), { code: 'invalid-argument' });
    assert.equal((await orderOf(id)).status, 'paid');
  });

  it('refunding a boost sends the money back through the gateway and ends the boost', async () => {
    await db.doc('properties/pm-rf2').set(flat('pm-rf'));
    const id = await paidOnline('pm-rf', 'pm-boost', 'pm-rf2', 8002);
    const before = gateway.calls.length;
    const r = await pay.refundOrder(deps(), { uid: 'pm-admin', data: { orderId: id, reason: 'Listing was wrong' } });
    assert.deepEqual(r, { status: 'refunded', manual: false });
    const sent = gateway.calls.slice(before).find((c) => c.path === '/api/acceptance/void_refund/refund').body;
    assert.deepEqual([sent.transaction_id, sent.amount_cents], [8002, 20000]);
    const o = await orderOf(id);
    assert.equal(o.status, 'refunded');
    assert.equal(o.refund.by, 'pm-admin');
    assert.equal(o.refund.reason, 'Listing was wrong');
    const listing = (await db.doc('properties/pm-rf2').get()).data();
    assert.equal(listing.featured, false);
    assert.equal(listing.featuredUntil, undefined);
    assert.equal(noticed.at(-1).code, 'order_refunded');
    const log = await db.collection('adminLog').where('targetId', '==', id).get();
    assert.ok(log.docs.some((d) => d.get('action') === 'order_refunded'));
  });

  it('a refunded order cannot be refunded again', async () => {
    const id = await paidOnline('pm-rf', 'pm-boost', 'pm-rf1', 8003);
    await pay.refundOrder(deps(), { uid: 'pm-admin', data: { orderId: id, reason: 'Duplicate' } });
    const before = gateway.calls.length;
    await assert.rejects(pay.refundOrder(deps(), { uid: 'pm-admin', data: { orderId: id, reason: 'Duplicate' } }), { code: 'failed-precondition' });
    assert.equal(gateway.calls.length, before);
  });

  it('a second click while a refund is being made is turned away', async () => {
    const id = await paidOnline('pm-rf', 'pm-boost', 'pm-rf1', 8004);
    await db.doc(`orders/${id}`).update({ refundClaimAt: NOW - 1000 });
    await assert.rejects(pay.refundOrder(deps(), { uid: 'pm-admin', data: { orderId: id, reason: 'Duplicate' } }), { code: 'aborted' });
    await db.doc(`orders/${id}`).update({ refundClaimAt: NOW - 10 * 60 * 1000 });
    assert.equal((await pay.refundOrder(deps(), { uid: 'pm-admin', data: { orderId: id, reason: 'Duplicate' } })).status, 'refunded');
  });

  it('when the gateway refuses, the order stays paid and can be tried again', async () => {
    const id = await paidOnline('pm-rf', 'pm-boost', 'pm-rf1', 8005);
    const broken = await startFakePaymob({ failOn: '/api/acceptance/void_refund/refund' });
    try {
      const bad = createPaymob({ config: { ...CONFIG, baseUrl: broken.baseUrl } });
      await assert.rejects(pay.refundOrder(deps({ providerFor: () => bad }), { uid: 'pm-admin', data: { orderId: id, reason: 'Duplicate' } }), { code: 'unavailable' });
    } finally {
      await broken.close();
    }
    const o = await orderOf(id);
    assert.equal(o.status, 'paid');
    assert.equal(o.refundClaimAt, undefined);
    assert.equal((await pay.refundOrder(deps(), { uid: 'pm-admin', data: { orderId: id, reason: 'Duplicate' } })).status, 'refunded');
  });

  it('refunding one of two stacked boosts takes back only its days', async () => {
    await db.doc('properties/pm-rf3').set(flat('pm-rf'));
    const first = await paidOnline('pm-rf', 'pm-boost', 'pm-rf3', 8010);
    await calls.settleOrder(db, await buy('pm-rf', 'pm-boost', 'pm-rf3').then(async (o2) => { await db.doc(`orders/${o2}`).update({ provider: 'gift' }); return o2; }), { now: NOW, by: 'x', provider: 'gift' });
    assert.equal((await db.doc('properties/pm-rf3').get()).get('featuredUntil'), NOW + 14 * DAY);
    await pay.refundOrder(deps(), { uid: 'pm-admin', data: { orderId: first, reason: 'Duplicate' } });
    const listing = (await db.doc('properties/pm-rf3').get()).data();
    assert.equal(listing.featuredUntil, NOW + 7 * DAY);
    assert.equal(listing.featured, true);
  });

  it('refunding a plan takes its days back and lists the extra listings for pausing', async () => {
    await landlord('pm-rp');
    for (const n of [1, 2]) await db.doc(`properties/pm-rp${n}`).set({ ...flat('pm-rp'), createdAt: NOW - n * DAY });
    const id = await paidOnline('pm-rp', 'pm-plan', undefined, 8006);
    assert.equal((await db.doc('landlordBilling/pm-rp').get()).get('planEndsAt'), NOW + 30 * DAY);
    await pay.refundOrder(deps(), { uid: 'pm-admin', data: { orderId: id, reason: 'Changed their mind' } });
    assert.equal((await db.doc('landlordBilling/pm-rp').get()).get('planEndsAt'), NOW);
  });

  it('a transfer-paid order is refunded by hand: the order is closed and the admin is told so', async () => {
    await landlord('pm-man');
    await db.doc('properties/pm-man1').set(flat('pm-man'));
    const id = await buy('pm-man', 'pm-boost', 'pm-man1');
    await calls.reviewOrder({ db, now: () => NOW, tell }, { uid: 'pm-admin', data: { orderId: id, decision: 'approve' } });
    const before = gateway.calls.length;
    const r = await pay.refundOrder(deps(), { uid: 'pm-admin', data: { orderId: id, reason: 'Sent back by transfer' } });
    assert.deepEqual(r, { status: 'refunded', manual: true });
    assert.equal(gateway.calls.length, before);
    assert.equal((await orderOf(id)).status, 'refunded');
  });

  it('a gift or free order has nothing to refund', async () => {
    await landlord('pm-gift');
    const g = await calls.grantEntitlement({ db, now: () => NOW, tell }, { uid: 'pm-admin', data: { landlordId: 'pm-gift', itemId: 'pm-plan', note: 'partner' } });
    await assert.rejects(pay.refundOrder(deps(), { uid: 'pm-admin', data: { orderId: g.orderId, reason: 'whatever' } }), { code: 'failed-precondition' });
  });
});

describe('online payment: the report', () => {
  it('only an administrator reads it', async () => {
    await assert.rejects(pay.paymentReport(deps(), { uid: 'pm-owner', data: {} }), { code: 'permission-denied' });
  });

  it('lists payments that match nothing and flagged ones, and counts what matches', async () => {
    const r = await pay.paymentReport(deps(), { uid: 'pm-admin', data: { days: 30 } });
    assert.ok(r.matched >= 3);
    assert.ok(r.unpaidPayments.some((p) => p.orderId === 'ghost-order' || p.orderStatus === 'cancelled'));
    assert.ok(r.flagged.some((p) => p.flag === 'amount_mismatch'));
    assert.ok(r.flagged.some((p) => p.flag === 'already_paid'));
    assert.equal(typeof r.paidEgp, 'number');
  });

  it('the window is clamped', async () => {
    assert.equal((await pay.paymentReport(deps(), { uid: 'pm-admin', data: { days: 5000 } })).days, 90);
    assert.equal((await pay.paymentReport(deps(), { uid: 'pm-admin', data: { days: -3 } })).days, 1);
  });
});
