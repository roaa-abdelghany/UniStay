import { HttpsError } from '../src/common/errors';
import { providersFromEnv } from '../src/app.module';
import { createPaymob } from '../src/payments/paymob';
import { CATALOG, CONFIG, DAY, NOW, flat, makeWorld } from './harness';

// eslint-disable-next-line @typescript-eslint/no-require-imports
const { startFakePaymob } = require('../../functions/test/fake-paymob');

type World = Awaited<ReturnType<typeof makeWorld>>;
let w: World;
beforeEach(async () => { w = await makeWorld(); });
afterEach(async () => { await w.close(); });

const code = (p: Promise<unknown>) => p.then(() => 'ok', (e: HttpsError) => e.code);

describe('the catalog', () => {
  it('only an administrator saves it, and a bad one is refused', async () => {
    expect(await code(w.service.setCatalog(undefined, CATALOG))).toBe('unauthenticated');
    expect(await code(w.service.setCatalog('owner', CATALOG))).toBe('permission-denied');
    expect(await code(w.service.setCatalog('admin', { items: [{ ...CATALOG.items[0], priceEgp: -5 }] }))).toBe('invalid-argument');
    expect(await w.service.setCatalog('admin', CATALOG)).toEqual({ items: 3, offers: 0 });
    expect(w.store.adminLog.filter((l) => l.action === 'catalog_saved').length).toBe(2);
  });

  it('is empty (nothing for sale) until one is saved', async () => {
    const fresh = await makeWorld({ saveCatalog: false });
    expect((await fresh.service.catalog()).items).toEqual([]);
    await fresh.close();
  });
});

describe('buying with a receipt', () => {
  it('students, strangers and other landlords cannot buy or boost someone else listing', async () => {
    expect(await code(w.service.createOrder(undefined, { itemId: 'pro' }))).toBe('unauthenticated');
    expect(await code(w.service.createOrder('student', { itemId: 'pro' }))).toBe('permission-denied');
    expect(await code(w.service.createOrder('owner', { itemId: 'nope' }))).toBe('not-found');
    expect(await code(w.service.createOrder('owner', { itemId: 'boost7' }))).toBe('invalid-argument');
    expect(await code(w.service.createOrder('owner', { itemId: 'boost7', propertyId: 'p2' }))).toBe('permission-denied');
    expect(w.store.orders.size).toBe(0);
  });

  it('prices on the server, ignores a price the client sends, and is idempotent for the same item', async () => {
    const a = await w.service.createOrder('owner', { itemId: 'pro', finalPrice: 1, price: 1 });
    expect(a).toMatchObject({ status: 'pending_payment', listPrice: 500, finalPrice: 500 });
    expect((await w.service.createOrder('owner', { itemId: 'pro' })).orderId).toBe(a.orderId);
    expect(w.store.orders.size).toBe(1);
  });

  it('receipt, then approval: pays once, issues a receipt number, starts the plan, tells the landlord', async () => {
    const { orderId } = await w.service.createOrder('owner', { itemId: 'pro' });
    expect(await code(w.service.attachReceipt('owner', { orderId, receiptPath: 'receipts/other/x.jpg' }))).toBe('invalid-argument');
    expect(await code(w.service.attachReceipt('other', { orderId, receiptPath: 'receipts/other/x.jpg' }))).toBe('permission-denied');
    await w.service.attachReceipt('owner', { orderId, receiptPath: 'receipts/owner/x.jpg' });
    expect((await w.store.order(orderId))!.status).toBe('awaiting_review');
    expect(await code(w.service.reviewOrder('owner', { orderId, decision: 'approve' }))).toBe('permission-denied');
    const r = await w.service.reviewOrder('admin', { orderId, decision: 'approve' });
    expect(r.receiptNo).toBe('UNI-2026-000001');
    expect((await w.store.order(orderId))!.receiptDeleteAt).toBe(NOW + 90 * DAY);
    expect(w.store.billings.get('owner')).toMatchObject({ planId: 'pro', planSlots: 5, planEndsAt: NOW + 30 * DAY });
    // approving again grants nothing more
    await w.service.reviewOrder('admin', { orderId, decision: 'approve' });
    expect(w.store.billings.get('owner')!.planEndsAt).toBe(NOW + 30 * DAY);
    expect(w.notices.filter((n) => n.code === 'order_paid').length).toBe(1);
  });

  it('a rejection needs a reason, is final, and tells the landlord', async () => {
    const { orderId } = await w.service.createOrder('owner', { itemId: 'pro' });
    await w.service.attachReceipt('owner', { orderId, receiptPath: 'receipts/owner/x.jpg' });
    expect(await code(w.service.reviewOrder('admin', { orderId, decision: 'reject', reason: 'no' }))).toBe('invalid-argument');
    await w.service.reviewOrder('admin', { orderId, decision: 'reject', reason: 'Amount does not match' });
    expect(await code(w.service.reviewOrder('admin', { orderId, decision: 'approve' }))).toBe('failed-precondition');
    expect(w.notices.at(-1)).toMatchObject({ code: 'order_rejected', args: { reason: 'Amount does not match' } });
  });

  it('a boost sets the listing featured, stacks, and a free item is paid at once', async () => {
    const a = await w.service.createOrder('owner', { itemId: 'boost7', propertyId: 'p1' });
    await w.service.reviewOrder('admin', { orderId: a.orderId, decision: 'approve' });
    expect(w.store.listings.get('p1')).toMatchObject({ featured: true, featuredUntil: NOW + 7 * DAY });
    w.store.orders.get(a.orderId)!.status = 'cancelled'; // free up the same-item rule for a second purchase
    const b = await w.service.createOrder('owner', { itemId: 'boost7', propertyId: 'p1' });
    await w.service.reviewOrder('admin', { orderId: b.orderId, decision: 'approve' });
    expect(w.store.listings.get('p1')!.featuredUntil).toBe(NOW + 14 * DAY);
    const free = await w.service.createOrder('owner', { itemId: 'gratis', propertyId: 'p1' });
    expect(free.status).toBe('paid');
  });

  it('at most five open orders; cancelling is the landlord only', async () => {
    for (let i = 1; i <= 5; i++) {
      w.store.listings.set(`q${i}`, flat('owner'));
      await w.service.createOrder('owner', { itemId: 'boost7', propertyId: `q${i}` });
    }
    expect(await code(w.service.createOrder('owner', { itemId: 'pro' }))).toBe('resource-exhausted');
    const [first] = await w.store.ordersOf('owner');
    expect(await code(w.service.cancelOrder('other', { orderId: first.id }))).toBe('permission-denied');
    expect((await w.service.cancelOrder('owner', { orderId: first.id })).status).toBe('cancelled');
  });

  it('a gift needs a note and a landlord, and logs who gave it', async () => {
    expect(await code(w.service.grant('owner', { landlordId: 'owner', itemId: 'pro', note: 'hello' }))).toBe('permission-denied');
    expect(await code(w.service.grant('admin', { landlordId: 'student', itemId: 'pro', note: 'hello' }))).toBe('invalid-argument');
    expect(await code(w.service.grant('admin', { landlordId: 'owner', itemId: 'pro', note: 'x' }))).toBe('invalid-argument');
    const r = await w.service.grant('admin', { landlordId: 'owner', itemId: 'pro', note: 'Launch partner' });
    expect(r.receiptNo).toMatch(/^UNI-2026-/);
    expect(w.store.adminLog.some((l) => l.action === 'entitlement_granted')).toBe(true);
  });

  it('receipt numbers never repeat when orders are settled at the same time', async () => {
    const ids: string[] = [];
    for (let i = 1; i <= 4; i++) {
      w.store.listings.set(`r${i}`, flat('owner'));
      ids.push((await w.service.createOrder('owner', { itemId: 'boost7', propertyId: `r${i}` })).orderId);
    }
    const done = await Promise.all(ids.map((orderId) => w.service.reviewOrder('admin', { orderId, decision: 'approve' })));
    expect(new Set(done.map((d) => d.receiptNo)).size).toBe(4);
  });
});

describe('online payment', () => {
  const start = async (itemId = 'boost7', propertyId: string | undefined = 'p1') => {
    const { orderId } = await w.service.createOrder('owner', { itemId, propertyId });
    const { url } = await w.service.startOnlinePayment('owner', { orderId });
    return { orderId, url, providerOrder: Number((await w.store.order(orderId))!.providerRef) };
  };

  it('gives a checkout link and ties the order to the gateway order', async () => {
    const { orderId, url } = await start();
    expect(url).toContain('/api/acceptance/iframes/777?payment_token=');
    expect((await w.store.order(orderId))!.provider).toBe('paymob');
    expect(w.gateway.calls.filter((c: any) => c.path === '/api/ecommerce/orders').at(-1).body).toMatchObject({ amount_cents: 20000, merchant_order_id: orderId });
  });

  it('is refused for another landlord, the wrong state, a switched-off catalog or a missing provider', async () => {
    const { orderId } = await w.service.createOrder('owner', { itemId: 'pro' });
    expect(await code(w.service.startOnlinePayment('other', { orderId }))).toBe('permission-denied');
    w.setProvider(null);
    expect(await code(w.service.startOnlinePayment('owner', { orderId }))).toBe('failed-precondition');
    w.setProvider(createPaymob({ config: { ...CONFIG, baseUrl: w.gateway.baseUrl } }));
    await w.service.setCatalog('admin', { ...CATALOG, payment: { onlineEnabled: false } });
    expect(await code(w.service.startOnlinePayment('owner', { orderId }))).toBe('failed-precondition');
  });

  it('checkout is opt-in even when Paymob credentials are configured', async () => {
    const { orderId } = await w.service.createOrder('owner', { itemId: 'pro' });
    w.providers.checkoutEnabled = false;
    expect(providersFromEnv({
      PAYMOB_API_KEY: 'key',
      PAYMOB_HMAC_SECRET: 'secret',
      PAYMOB_INTEGRATION_ID: '1',
      PAYMOB_IFRAME_ID: '2',
    }).checkoutEnabled).toBe(false);
    expect(await code(w.service.startOnlinePayment('owner', { orderId }))).toBe('failed-precondition');
    expect((await w.store.order(orderId))!.provider).toBe('manual');
  });

  it('a failing gateway gives a plain error and leaves the order alone', async () => {
    const broken = await startFakePaymob({ failOn: '/api/ecommerce/orders' });
    try {
      w.setProvider(createPaymob({ config: { ...CONFIG, baseUrl: broken.baseUrl } }));
      const { orderId } = await w.service.createOrder('owner', { itemId: 'pro' });
      expect(await code(w.service.startOnlinePayment('owner', { orderId }))).toBe('unavailable');
      expect((await w.store.order(orderId))!.provider).toBe('manual');
    } finally {
      await broken.close();
    }
  });

  it('callbacks: forged, failed, wrong amount, unknown order and foreign gateway order change nothing', async () => {
    const { orderId, providerOrder } = await start();
    expect((await w.send({ orderId, amountEgp: 200, id: 1, providerOrder }, 'not-the-secret')).status).toBe(401);
    expect(w.store.payments.size).toBe(0);
    await w.send({ orderId, amountEgp: 200, id: 2, success: false, providerOrder });
    await w.send({ orderId, amountEgp: 200, id: 3, pending: true, providerOrder });
    await w.send({ orderId, amountEgp: 100, id: 4, providerOrder });
    await w.send({ orderId: 'ghost', amountEgp: 200, id: 5 });
    await w.send({ orderId, amountEgp: 200, id: 6, providerOrder: 1 });
    expect((await w.store.order(orderId))!.status).toBe('pending_payment');
    const flags = Object.fromEntries([...w.store.payments].map(([k, v]) => [k, v.flag]));
    expect(flags).toMatchObject({ 'paymob-4': 'amount_mismatch', 'paymob-5': 'unknown_order', 'paymob-6': 'provider_order_mismatch' });
  });

  it('a good callback pays once; a replay and a second payment do not apply again', async () => {
    const { orderId, providerOrder } = await start();
    await w.send({ orderId, amountEgp: 200, id: 10, providerOrder });
    const o = (await w.store.order(orderId))!;
    expect(o).toMatchObject({ status: 'paid', provider: 'paymob' });
    expect(o.receiptNo).toMatch(/^UNI-2026-\d{6}$/);
    expect(w.store.listings.get('p1')).toMatchObject({ featured: true, featuredUntil: NOW + 7 * DAY });
    expect(w.store.payments.get('paymob-10')!.applied).toBe(true);
    await w.send({ orderId, amountEgp: 200, id: 10, providerOrder });
    await w.send({ orderId, amountEgp: 200, id: 11, providerOrder });
    expect(w.store.payments.get('paymob-11')!.flag).toBe('already_paid');
    expect(w.store.listings.get('p1')!.featuredUntil).toBe(NOW + 7 * DAY);
    expect(w.notices.filter((n) => n.code === 'order_paid').length).toBe(1);
  });

  it('a payment for a cancelled order is flagged for a person to refund', async () => {
    const { orderId, providerOrder } = await start('pro', undefined);
    await w.service.cancelOrder('owner', { orderId });
    await w.send({ orderId, amountEgp: 500, id: 20, providerOrder });
    expect(w.store.payments.get('paymob-20')!.flag).toBe('order_cancelled');
  });

  it('a plan paid online starts the plan', async () => {
    const { orderId, providerOrder } = await start('pro', undefined);
    await w.send({ orderId, amountEgp: 500, id: 21, providerOrder });
    expect(w.store.billings.get('owner')).toMatchObject({ planId: 'pro', planEndsAt: NOW + 30 * DAY });
  });
});

describe('refunds', () => {
  const paid = async (itemId: string, propertyId: string | undefined, txn: number) => {
    const { orderId } = await w.service.createOrder('owner', { itemId, propertyId });
    await w.service.startOnlinePayment('owner', { orderId });
    await w.send({ orderId, amountEgp: itemId === 'pro' ? 500 : 200, id: txn, providerOrder: Number((await w.store.order(orderId))!.providerRef) });
    return orderId;
  };

  it('only an administrator, with a reason', async () => {
    const id = await paid('boost7', 'p1', 1);
    expect(await code(w.service.refundOrder('owner', { orderId: id, reason: 'please' }))).toBe('permission-denied');
    expect(await code(w.service.refundOrder(undefined, { orderId: id, reason: 'please' }))).toBe('unauthenticated');
    expect(await code(w.service.refundOrder('admin', { orderId: id, reason: 'no' }))).toBe('invalid-argument');
  });

  it('a boost goes back through the gateway and ends; the refund is once only', async () => {
    const id = await paid('boost7', 'p1', 2);
    const before = w.gateway.calls.length;
    expect(await w.service.refundOrder('admin', { orderId: id, reason: 'Listing was wrong' })).toEqual({ status: 'refunded', manual: false });
    expect(w.gateway.calls.slice(before).find((c: any) => c.path.endsWith('/refund')).body).toMatchObject({ transaction_id: 2, amount_cents: 20000 });
    expect(w.store.listings.get('p1')).toMatchObject({ featured: false });
    expect('featuredUntil' in w.store.listings.get('p1')!).toBe(false);
    expect((await w.store.order(id))!).toMatchObject({ status: 'refunded', refund: { by: 'admin', reason: 'Listing was wrong' } });
    expect(w.notices.at(-1)!.code).toBe('order_refunded');
    const calls = w.gateway.calls.length;
    expect(await code(w.service.refundOrder('admin', { orderId: id, reason: 'Duplicate' }))).toBe('failed-precondition');
    expect(w.gateway.calls.length).toBe(calls);
  });

  it('one of two stacked boosts takes back only its own days', async () => {
    const first = await paid('boost7', 'p1', 3);
    w.store.orders.get(first)!.itemId = 'x'; // lets a second boost of the same item be bought
    const second = await paid('boost7', 'p1', 4);
    expect(w.store.listings.get('p1')!.featuredUntil).toBe(NOW + 14 * DAY);
    await w.service.refundOrder('admin', { orderId: second, reason: 'Duplicate' });
    expect(w.store.listings.get('p1')).toMatchObject({ featured: true, featuredUntil: NOW + 7 * DAY });
  });

  it('a second click while a refund is in progress is turned away', async () => {
    const id = await paid('boost7', 'p1', 5);
    w.store.orders.get(id)!.refundClaimAt = NOW - 1000;
    expect(await code(w.service.refundOrder('admin', { orderId: id, reason: 'Duplicate' }))).toBe('aborted');
    w.store.orders.get(id)!.refundClaimAt = NOW - 10 * 60 * 1000;
    expect((await w.service.refundOrder('admin', { orderId: id, reason: 'Duplicate' })).status).toBe('refunded');
  });

  it('when the gateway refuses, the order stays paid and can be tried again', async () => {
    const id = await paid('boost7', 'p1', 6);
    const broken = await startFakePaymob({ failOn: '/api/acceptance/void_refund/refund' });
    const good = w.providers.get('paymob');
    try {
      w.setProvider(createPaymob({ config: { ...CONFIG, baseUrl: broken.baseUrl } }));
      expect(await code(w.service.refundOrder('admin', { orderId: id, reason: 'Duplicate' }))).toBe('unavailable');
    } finally {
      await broken.close();
    }
    expect((await w.store.order(id))!).toMatchObject({ status: 'paid', refundClaimAt: 0 });
    w.setProvider(good);
    expect((await w.service.refundOrder('admin', { orderId: id, reason: 'Duplicate' })).status).toBe('refunded');
  });

  it('a plan takes its days back', async () => {
    const id = await paid('pro', undefined, 7);
    await w.service.refundOrder('admin', { orderId: id, reason: 'Changed their mind' });
    expect(w.store.billings.get('owner')!.planEndsAt).toBe(NOW);
  });

  it('a transfer-paid order is closed and the admin is told to send the money by hand; a gift has nothing to refund', async () => {
    const { orderId } = await w.service.createOrder('owner', { itemId: 'boost7', propertyId: 'p1' });
    await w.service.reviewOrder('admin', { orderId, decision: 'approve' });
    const before = w.gateway.calls.length;
    expect(await w.service.refundOrder('admin', { orderId, reason: 'Sent back by transfer' })).toEqual({ status: 'refunded', manual: true });
    expect(w.gateway.calls.length).toBe(before);
    const g = await w.service.grant('admin', { landlordId: 'owner', itemId: 'pro', note: 'partner' });
    expect(await code(w.service.refundOrder('admin', { orderId: g.orderId, reason: 'whatever' }))).toBe('failed-precondition');
  });
});

describe('the payment report', () => {
  it('only for an administrator; clamps the window; lists what does not add up', async () => {
    expect(await code(w.service.paymentReport('owner', {}))).toBe('permission-denied');
    expect((await w.service.paymentReport('admin', { days: 5000 })).days).toBe(90);
    expect((await w.service.paymentReport('admin', { days: -3 })).days).toBe(1);
    const { orderId } = await w.service.createOrder('owner', { itemId: 'boost7', propertyId: 'p1' });
    await w.service.startOnlinePayment('owner', { orderId });
    const providerOrder = Number((await w.store.order(orderId))!.providerRef);
    await w.send({ orderId, amountEgp: 200, id: 30, providerOrder });
    w.clock.now += 1000;
    await w.send({ orderId, amountEgp: 100, id: 31, providerOrder });
    const r = await w.service.paymentReport('admin', { days: 30 });
    expect(r.matched).toBe(1);
    expect(r.paidEgp).toBe(200);
    expect(r.flagged.map((f: any) => f.flag)).toEqual(['amount_mismatch']);
  });
});
