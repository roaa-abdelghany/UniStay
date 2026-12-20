'use strict';

// Online payment for orders: starting a checkout, the callback the provider (Paymob) sends, refunds, and the
// report that checks the provider's payments against our orders. The provider itself is passed in (`providerFor`),
// so the tests run all of it against a fake gateway.
//
// Money is only ever marked received here after the callback's signature, the order's price and its state have
// all been checked. A payment that does not fit is recorded and flagged for a person, never silently applied.

const { HttpsError } = require('firebase-functions/v2/https');
const { FieldValue } = require('firebase-admin/firestore');
const b = require('./billing');
const calls = require('./billing-calls');

const CLAIM_MS = 5 * 60 * 1000;
const REPORT_DAYS = 90;
const REPORT_LIMIT = 500;

const denied = (msg = 'Not allowed.') => new HttpsError('permission-denied', msg);
const invalid = (msg) => new HttpsError('invalid-argument', msg);
const isDocId = (v) => typeof v === 'string' && /^[A-Za-z0-9_-]{1,128}$/.test(v);

async function requireAdmin(db, uid) {
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.');
  if (!(await db.doc(`admins/${uid}`).get()).exists) throw denied('Administrators only.');
}

/** `startOnlinePayment`: data { orderId }. Resolves to { url } of the provider's checkout page. */
async function startOnlinePayment({ db, now = Date.now, providerFor }, { uid, data }) {
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.');
  const orderId = data?.orderId;
  if (!isDocId(orderId)) throw invalid('Name the order.');
  const ref = db.doc(`orders/${orderId}`);
  const snap = await ref.get();
  if (!snap.exists || snap.get('landlordId') !== uid) throw denied('Not your order.');
  if (snap.get('status') !== 'pending_payment') {
    throw new HttpsError('failed-precondition', `The order is ${snap.get('status')}.`);
  }
  if (!(snap.get('finalPrice') > 0)) throw new HttpsError('failed-precondition', 'Nothing to pay.');
  const catalog = await calls.readCatalog(db);
  const provider = providerFor('paymob');
  if (!catalog.payment.onlineEnabled || !provider) {
    throw new HttpsError('failed-precondition', 'Paying online is not available. Use a transfer and upload the receipt.');
  }
  const profile = await db.doc(`users/${uid}`).get();
  const private_ = await db.doc(`users/${uid}/private/contact`).get().catch(() => null);
  let checkout;
  try {
    checkout = await provider.createCheckout(
      { id: orderId, finalPrice: snap.get('finalPrice') },
      { name: profile.get('name'), email: profile.get('email'), phone: private_?.get('phone') || profile.get('phone') },
    );
  } catch (e) {
    console.error('checkout failed', e.status || '', e.message);
    throw new HttpsError('unavailable', 'The payment service did not answer. Try again, or pay by transfer.');
  }
  await ref.update({ provider: 'paymob', providerRef: checkout.providerRef, checkoutAt: now(), updatedAt: now() });
  return { url: checkout.url };
}

/**
 * The provider's callback. Resolves to { status, body } for the HTTP reply: 401 for a bad signature (nothing is
 * read), 200 once the payment is recorded (even when it cannot be applied, so the provider stops retrying).
 * A thrown error makes the endpoint answer 500, and the provider tries again later.
 */
async function handleWebhook({ db, now = Date.now, tell, provider }, { hmac, body }) {
  const checked = provider.verifyWebhook({ hmac, body });
  if (!checked.valid) return { status: 401, body: 'bad signature' };
  const e = checked.event;
  if (!e.transactionId || e.transactionId === 'undefined') return { status: 400, body: 'no transaction' };
  const t = now();
  const isRefund = e.refunded || e.parent;
  const payRef = db.doc(`payments/paymob-${e.transactionId}${isRefund ? '-refund' : ''}`);
  const base = {
    provider: 'paymob', transactionId: e.transactionId, orderId: e.orderId, providerOrder: e.providerOrder,
    amountCents: e.amountCents, currency: e.currency, success: e.success || (isRefund && !e.voided), refund: isRefund,
    receivedAt: t, flag: '',
  };
  const first = await db.runTransaction(async (tx) => {
    const seen = await tx.get(payRef);
    if (seen.exists) return false;
    tx.create(payRef, base);
    return true;
  });
  if (!first || isRefund || !e.success) return { status: 200, body: 'ok' };

  const flag = (why) => payRef.update({ flag: why });
  if (!isDocId(e.orderId)) {
    await flag('unknown_order');
    return { status: 200, body: 'ok' };
  }
  const order = await db.doc(`orders/${e.orderId}`).get();
  if (!order.exists) {
    await flag('unknown_order');
  } else if (e.currency !== 'EGP' || e.amountCents !== order.get('finalPrice') * 100) {
    await flag('amount_mismatch');
  } else if (order.get('providerRef') && order.get('providerRef') !== e.providerOrder) {
    await flag('provider_order_mismatch');
  } else if (order.get('status') === 'paid') {
    await flag('already_paid');
  } else if (!calls.OPEN.includes(order.get('status'))) {
    await flag(`order_${order.get('status')}`);
  } else {
    try {
      const settled = await calls.settleOrder(db, e.orderId, {
        now: t, by: 'paymob', provider: 'paymob',
        log: { adminId: 'paymob', action: 'order_paid_online', targetId: e.orderId, summary: `Paid online, transaction ${e.transactionId}` },
      });
      await calls.afterPaid(db, settled, { now: t, tell });
      await payRef.update({ applied: true });
    } catch (err) {
      if (err instanceof HttpsError) await flag('not_applied'); else throw err;
    }
  }
  return { status: 200, body: 'ok' };
}

/** `refundOrder`: data { orderId, reason }. Administrators only. Gives the money back and takes the perk back. */
async function refundOrder({ db, now = Date.now, tell, providerFor }, { uid, data }) {
  await requireAdmin(db, uid);
  const { orderId } = data || {};
  const reason = typeof data?.reason === 'string' ? data.reason.trim() : '';
  if (!isDocId(orderId)) throw invalid('Name the order.');
  if (reason.length < 3 || reason.length > 300) throw invalid('Give a reason of 3 to 300 characters.');
  const ref = db.doc(`orders/${orderId}`);
  const t = now();

  // Claim the refund so two clicks (or two admins) cannot both send money back.
  const order = await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) throw new HttpsError('not-found', 'No such order.');
    if (!b.canMove(snap.get('status'), 'refunded')) throw new HttpsError('failed-precondition', `The order is ${snap.get('status')}.`);
    if (!(snap.get('finalPrice') > 0)) throw new HttpsError('failed-precondition', 'Nothing was paid for this order.');
    const claimed = Number(snap.get('refundClaimAt')) || 0;
    if (claimed && t - claimed < CLAIM_MS) throw new HttpsError('aborted', 'A refund of this order is already being made.');
    tx.update(ref, { refundClaimAt: t });
    return snap.data();
  });

  let refundRef = '';
  try {
    if (order.provider === 'paymob') {
      const provider = providerFor('paymob');
      if (!provider) throw new HttpsError('failed-precondition', 'Paymob is not set up, so it cannot send the money back.');
      const payments = await db.collection('payments').where('orderId', '==', orderId).get();
      const payment = payments.docs.map((d) => d.data()).find((p) => p.success && !p.refund);
      if (!payment) throw new HttpsError('failed-precondition', 'No successful payment is recorded for this order.');
      refundRef = (await provider.refund(payment.transactionId, order.finalPrice)).refundId;
    }
  } catch (err) {
    await ref.update({ refundClaimAt: FieldValue.delete() });
    if (err instanceof HttpsError) throw err;
    console.error('refund failed', err.status || '', err.message);
    throw new HttpsError('unavailable', 'The payment service did not accept the refund. Nothing was changed.');
  }

  // The money is back (or, for a transfer, you are sending it by hand): end the order and the perk.
  await db.runTransaction(async (tx) => {
    const billingRef = db.doc(`landlordBilling/${order.landlordId}`);
    const propertyRef = order.propertyId ? db.doc(`properties/${order.propertyId}`) : null;
    const [billing, property] = await Promise.all([tx.get(billingRef), propertyRef ? tx.get(propertyRef) : Promise.resolve(null)]);
    if (order.itemKind === 'plan' && billing.exists && billing.get('planId') === order.itemId) {
      tx.update(billingRef, { planEndsAt: b.afterRefund(order, billing.data(), t).planEndsAt, planNoticeSent: 0 });
    } else if (order.itemKind === 'boost' && property?.exists) {
      const until = b.afterRefund(order, property.data(), t).featuredUntil;
      if (until <= t) tx.update(propertyRef, { featured: false, featuredUntil: FieldValue.delete() });
      else tx.update(propertyRef, { featuredUntil: until });
      tx.set(db.doc(`promotions/${orderId}`), { status: 'refunded', endsAt: Math.min(until, t) }, { merge: true });
    }
    tx.update(ref, {
      status: 'refunded', updatedAt: t, refundClaimAt: FieldValue.delete(),
      refund: { by: uid, at: t, reason, providerRef: refundRef },
    });
    calls.logAction(tx, db, { adminId: uid, action: 'order_refunded', targetId: orderId, summary: `Refunded ${order.finalPrice} EGP: ${reason}`, now: t });
  });
  if (order.itemKind === 'plan') await calls.reconcileSlots(db, order.landlordId, { now: t, tell });
  if (tell) await tell({ uid: order.landlordId, eventId: `order-refunded-${orderId}`, code: 'order_refunded', args: { item: order.itemNameEn, amount: String(order.finalPrice) } });
  return { status: 'refunded', manual: order.provider !== 'paymob' };
}

/** `paymentReport`: data { days }. Administrators only. What the provider took against what we marked paid. */
async function paymentReport({ db, now = Date.now }, { uid, data }) {
  await requireAdmin(db, uid);
  const days = Math.min(REPORT_DAYS, Math.max(1, Math.floor(Number(data?.days) || 30)));
  const since = now() - days * b.DAY;
  const [orders, payments] = await Promise.all([
    db.collection('orders').where('createdAt', '>=', since).orderBy('createdAt', 'desc').limit(REPORT_LIMIT).get(),
    db.collection('payments').where('receivedAt', '>=', since).orderBy('receivedAt', 'desc').limit(REPORT_LIMIT).get(),
  ]);
  const online = orders.docs.map((d) => ({ id: d.id, ...d.data() })).filter((o) => o.provider === 'paymob');
  const taken = payments.docs.map((d) => d.data());
  const report = b.reconcile(online, taken);
  return {
    days, orders: online.length, payments: taken.length, ...report,
    flagged: taken.filter((p) => p.flag).map((p) => ({ orderId: p.orderId, transactionId: p.transactionId, flag: p.flag, amountEgp: p.amountCents / 100 })),
    truncated: orders.size >= REPORT_LIMIT || payments.size >= REPORT_LIMIT,
  };
}

module.exports = { startOnlinePayment, handleWebhook, refundOrder, paymentReport };
