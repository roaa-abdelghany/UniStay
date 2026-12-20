// The same checks against every storage adapter. The memory one always runs. PostgreSQL runs only when
// TEST_DATABASE_URL points at a database you do not mind the tests writing to (they use a schema of their own
// and remove it afterwards):  TEST_DATABASE_URL=postgres://user:pass@localhost:5432/unistay_test npm test
import { Pool } from 'pg';
import { MemoryBillingStore } from '../src/billing/memory.store';
import { PgBillingStore } from '../src/billing/pg.store';
import { BillingStore } from '../src/billing/store';

const url = process.env.TEST_DATABASE_URL;

type Make = () => Promise<{ store: BillingStore; seed: (s: Seed) => Promise<void>; done: () => Promise<void> }>;
interface Seed { users?: any[]; admins?: string[]; listings?: any[] }

const memory: Make = async () => {
  const store = new MemoryBillingStore();
  return {
    store,
    seed: async (s) => {
      for (const u of s.users ?? []) store.users.set(u.id, u);
      for (const a of s.admins ?? []) store.admins.add(a);
      for (const l of s.listings ?? []) store.listings.set(l.id, l);
    },
    done: async () => undefined,
  };
};

const postgres: Make = async () => {
  const schema = `t_${Math.random().toString(36).slice(2, 10)}`;
  const admin = new Pool({ connectionString: url });
  await admin.query(`create schema ${schema}`);
  const scoped = `${url}${url!.includes('?') ? '&' : '?'}options=-c%20search_path%3D${schema}`;
  const store = await PgBillingStore.connect(scoped);
  return {
    store,
    seed: async (s) => {
      for (const u of s.users ?? []) await admin.query(`insert into ${schema}.users (id, role, name, email, phone, suspended) values ($1,$2,$3,$4,$5,$6)`, [u.id, u.role, u.name, u.email, u.phone, u.suspended]);
      for (const a of s.admins ?? []) await admin.query(`insert into ${schema}.admins (user_id) values ($1)`, [a]);
      for (const { id, landlordId, ...rest } of s.listings ?? []) await admin.query(`insert into ${schema}.listings (id, landlord_id, data) values ($1,$2,$3)`, [id, landlordId, rest]);
    },
    done: async () => {
      await (store as PgBillingStore).close();
      await admin.query(`drop schema ${schema} cascade`);
      await admin.end();
    },
  };
};

const adapters: [string, Make][] = [['memory', memory], ...(url ? ([['postgres', postgres]] as [string, Make][]) : [])];
if (!url) console.warn('store.contract: TEST_DATABASE_URL is not set, so the PostgreSQL adapter is not tested.');

describe.each(adapters)('billing store contract: %s', (_name, make) => {
  let store: BillingStore;
  let seed: (s: Seed) => Promise<void>;
  let done: () => Promise<void>;
  beforeEach(async () => {
    ({ store, seed, done } = await make());
    await seed({
      users: [{ id: 'l1', role: 'landlord', name: 'Omar', email: 'o@example.test', phone: '0100', suspended: false }],
      admins: ['a1'],
      listings: [{ id: 'p1', landlordId: 'l1', title: 'Flat', featuredUntil: 5, featured: true }],
    });
  });
  afterEach(async () => done());

  const order = (over: any = {}) => ({ landlordId: 'l1', status: 'pending_payment', createdAt: 100, itemId: 'pro', ...over });

  it('catalog: nothing until saved, then what was saved', async () => {
    expect(await store.catalog()).toBeNull();
    await store.saveCatalog({ items: [], currency: 'EGP' });
    await store.saveCatalog({ items: [{ id: 'x' }], currency: 'EGP' });
    expect(await store.catalog()).toEqual({ items: [{ id: 'x' }], currency: 'EGP' });
  });

  it('users and admins', async () => {
    expect(await store.user('l1')).toMatchObject({ id: 'l1', role: 'landlord', suspended: false });
    expect(await store.user('nobody')).toBeNull();
    expect(await store.isAdmin('a1')).toBe(true);
    expect(await store.isAdmin('l1')).toBe(false);
  });

  it('orders: create, read, filter by landlord and status, newest first', async () => {
    const a = await store.createOrder(order({ createdAt: 100 }));
    const b = await store.createOrder(order({ createdAt: 300, status: 'paid' }));
    await store.createOrder(order({ landlordId: 'l2', createdAt: 200 }));
    expect((await store.order(a))!).toMatchObject({ id: a, status: 'pending_payment' });
    expect(await store.order('missing')).toBeNull();
    expect((await store.ordersOf('l1')).map((o) => o.id)).toEqual([b, a]);
    expect((await store.ordersOf('l1', ['pending_payment'])).map((o) => o.id)).toEqual([a]);
    expect((await store.ordersByStatus('paid', 10)).map((o) => o.id)).toEqual([b]);
    expect((await store.ordersByStatus(null, 2)).length).toBe(2);
    expect((await store.ordersSince(150, 10)).map((o) => o.createdAt)).toEqual([300, 200]);
  });

  it('a unit of work that fails changes nothing', async () => {
    const id = await store.createOrder(order());
    await expect(store.tx(async (t) => {
      await t.putOrder(id, { status: 'paid' });
      await t.putBilling('l1', { planId: 'pro' });
      await t.patchListing('p1', { featured: false });
      await t.nextReceiptNumber();
      throw new Error('boom');
    })).rejects.toThrow('boom');
    expect((await store.order(id))!.status).toBe('pending_payment');
    expect(await store.tx((t) => t.billing('l1'))).toBeNull();
    expect((await store.listing('p1'))!.featured).toBe(true);
    expect(await store.tx((t) => t.nextReceiptNumber())).toBe(1);
  });

  it('a unit of work that finishes keeps all of it, merging fields and removing the ones named', async () => {
    const id = await store.createOrder(order());
    await store.tx(async (t) => {
      await t.putOrder(id, { status: 'paid', receiptNo: 'UNI-1' });
      await t.putBilling('l1', { planId: 'pro', planSlots: 5 });
      await t.putBilling('l1', { planSlots: 6 });
      await t.patchListing('p1', { featured: false }, ['featuredUntil']);
      await t.putPromotion(id, { status: 'active', endsAt: 9 });
      await t.putPromotion(id, { status: 'refunded' });
      await t.log({ adminId: 'a1', action: 'x', targetId: id, summary: 's', at: 1 });
    });
    expect((await store.order(id))!).toMatchObject({ status: 'paid', receiptNo: 'UNI-1', landlordId: 'l1' });
    expect(await store.tx((t) => t.billing('l1'))).toEqual({ planId: 'pro', planSlots: 6 });
    const listing = (await store.listing('p1'))!;
    expect(listing.featured).toBe(false);
    expect('featuredUntil' in listing).toBe(false);
    expect(listing.landlordId).toBe('l1');
    expect((await store.ordersByStatus('paid', 10)).length).toBe(1);
  });

  it('receipt numbers count up and are never given twice, even at the same time', async () => {
    const numbers = await Promise.all([1, 2, 3, 4, 5].map(() => store.tx((t) => t.nextReceiptNumber())));
    expect([...numbers].sort()).toEqual([1, 2, 3, 4, 5]);
  });

  it('two units of work on the same order run one after the other', async () => {
    const id = await store.createOrder(order({ count: 0 }));
    await Promise.all([1, 2, 3, 4, 5, 6].map(() => store.tx(async (t) => {
      const o = (await t.order(id))!;
      await new Promise((r) => setTimeout(r, 5));
      await t.putOrder(id, { count: o.count + 1 });
    })));
    expect((await store.order(id))!.count).toBe(6);
  });

  it('payments: stored once, patched, found by order and by time', async () => {
    expect(await store.createPayment('paymob-1', { orderId: 'o1', receivedAt: 10, success: true, flag: '' })).toBe(true);
    expect(await store.createPayment('paymob-1', { orderId: 'o1', receivedAt: 99, success: false, flag: '' })).toBe(false);
    await store.createPayment('paymob-2', { orderId: 'o2', receivedAt: 20, success: true, flag: '' });
    await store.patchPayment('paymob-1', { flag: 'already_paid', applied: true });
    expect((await store.paymentsOf('o1'))[0]).toMatchObject({ id: 'paymob-1', receivedAt: 10, flag: 'already_paid', applied: true });
    expect((await store.paymentsSince(15, 10)).map((p) => p.id)).toEqual(['paymob-2']);
    expect((await store.paymentsSince(0, 1)).map((p) => p.id)).toEqual(['paymob-2']);
  });
});
