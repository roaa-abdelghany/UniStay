import { Pool } from 'pg';
import { PgBillingStore } from '../src/billing/pg.store';
import { Rows } from '../src/migrate/activity';
import { BillingSource, copyBilling } from '../src/migrate/billing';
import { BillingTarget, PgBillingTarget } from '../src/migrate/target';

type Docs = Record<string, Record<string, any>>;
const rows = (docs: Docs): Rows => (async function* () { for (const e of Object.entries(docs)) yield e; })();

const source = (over: Partial<{ counter: number; orders: Docs }> = {}): BillingSource => {
  const orders = over.orders ?? {
    o1: { landlordId: 'l', status: 'paid', receiptNo: 'UNI-2026-000007', createdAt: 5, finalPrice: 100 },
    o2: { landlordId: 'l', status: 'pending_payment', receiptNo: '', createdAt: 6 },
    bad: { status: 'paid' },
  };
  return {
    catalog: async () => ({ items: [], offers: [], freeTier: { enabled: false, listings: 0 }, payment: { onlineEnabled: false } }),
    counter: async () => over.counter ?? 3,
    orders: () => rows(orders),
    billings: () => rows({ l: { planId: 'pro', planEndsAt: 100 } }),
    promotions: () => rows({ o1: { landlordId: 'l', status: 'active', endsAt: 100 } }),
    payments: () => rows({ 'paymob-1': { orderId: 'o1', success: true, receivedAt: 5 } }),
  };
};

const spy = () => {
  const seen: string[] = [];
  let counter = -1;
  const to: BillingTarget = {
    putCatalog: async () => void seen.push('catalog'),
    putOrder: async (id) => void seen.push(id),
    putBilling: async (id) => void seen.push(`billing ${id}`),
    putPromotion: async (id) => void seen.push(`promo ${id}`),
    putPayment: async (id) => void seen.push(id),
    raiseReceiptCounter: async (n) => void (counter = n),
  };
  return { to, seen, counter: () => counter };
};

describe('copying billing', () => {
  it('copies everything and carries the receipt numbers on from the highest given', async () => {
    const s = spy();
    const report = await copyBilling(source(), s.to);
    expect(report.orders).toMatchObject({ read: 3, written: 2 });
    expect(s.seen).toEqual(['catalog', 'o1', 'o2', 'billing l', 'promo o1', 'paymob-1']);
    expect(s.counter()).toBe(7);
    const kept = spy();
    await copyBilling(source({ counter: 40 }), kept.to);
    expect(kept.counter()).toBe(40);
  });

  it('a dry run writes nothing', async () => {
    const s = spy();
    const report = await copyBilling(source(), s.to, { dryRun: true });
    expect(report.receiptCounter).toBe(7);
    expect(s.seen).toEqual([]);
    expect(s.counter()).toBe(-1);
  });
});

// Against PostgreSQL, on a throwaway schema. Runs only with TEST_DATABASE_URL (CI sets it).
const url = process.env.TEST_DATABASE_URL;
(url ? describe : describe.skip)('copying billing into PostgreSQL', () => {
  const schema = `t_${Math.random().toString(36).slice(2, 10)}`;
  let admin: Pool;
  let store: PgBillingStore;
  beforeAll(async () => {
    admin = new Pool({ connectionString: url });
    await admin.query(`create schema ${schema}`);
    store = await PgBillingStore.connect(`${url}${url!.includes('?') ? '&' : '?'}options=-c%20search_path%3D${schema}`);
  });
  afterAll(async () => {
    await store.close();
    await admin.query(`drop schema ${schema} cascade`);
    await admin.end();
  });

  it('is read back by the billing store, twice over, and the next receipt follows', async () => {
    const to = new PgBillingTarget(store.pool);
    await copyBilling(source(), to);
    await copyBilling(source(), to);
    expect(await store.order('o1')).toMatchObject({ status: 'paid', receiptNo: 'UNI-2026-000007' });
    expect(await store.ordersOf('l')).toHaveLength(2);
    expect(await store.paymentsOf('o1')).toHaveLength(1);
    expect((await store.catalog())?.payment).toEqual({ onlineEnabled: false });
    expect(await store.tx((tx) => tx.nextReceiptNumber())).toBe(8);
    expect(await store.tx((tx) => tx.billing('l'))).toMatchObject({ planId: 'pro' });
  });
});
