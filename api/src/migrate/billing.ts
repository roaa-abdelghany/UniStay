import { Doc } from '../billing/store';
import { BillingTarget } from './target';
import { Rows, Tally } from './activity';

// The copy of billing (Stage 2.4 of docs/plans/DEPLOY.md): prices and offers, orders, plans, promotions, payments and the
// receipt counter. Run it once, with online payment switched off, just before Paymob is pointed at the API. It only READS
// Firestore. Receipt numbers carry on: the counter is never set below the highest number already given.

export interface BillingSource {
  catalog(): Promise<Record<string, any> | null>;
  counter(): Promise<number>;
  orders(): Rows;
  billings(): Rows;
  promotions(): Rows;
  payments(): Rows;
}

export type BillingReport = Record<'orders' | 'billings' | 'promotions' | 'payments', Tally> & { dryRun: boolean; catalog: boolean; receiptCounter: number };

export async function copyBilling(source: BillingSource, to: BillingTarget, opts: { dryRun?: boolean } = {}): Promise<BillingReport> {
  const dryRun = opts.dryRun === true;
  const tally = (): Tally => ({ read: 0, written: 0, skipped: [] });
  const r: BillingReport = { dryRun, catalog: false, receiptCounter: 0, orders: tally(), billings: tally(), promotions: tally(), payments: tally() };
  const each = async (rows: Rows, t: Tally, valid: (d: Doc) => string | null, put: (id: string, d: Doc) => Promise<void>) => {
    for await (const [id, d] of rows) {
      t.read++;
      const why = valid(d);
      if (why) { t.skipped.push({ id, reason: why }); continue; }
      if (!dryRun) await put(id, d);
      t.written++;
    }
  };

  const catalog = await source.catalog();
  if (catalog) {
    if (!dryRun) await to.putCatalog(catalog);
    r.catalog = true;
  }
  let highest = await source.counter();
  await each(source.orders(), r.orders,
    (d) => (typeof d.landlordId !== 'string' || !d.landlordId ? 'no landlord' : typeof d.status !== 'string' ? 'no status' : null),
    (id, d) => to.putOrder(id, d));
  // Numbers already on receipts, even if the counter document was lost.
  for await (const [, d] of source.orders()) {
    const n = Number(/(\d+)$/.exec(String(d.receiptNo ?? ''))?.[1] ?? 0);
    if (n > highest) highest = n;
  }
  await each(source.billings(), r.billings, () => null, (id, d) => to.putBilling(id, d));
  await each(source.promotions(), r.promotions, () => null, (id, d) => to.putPromotion(id, d));
  await each(source.payments(), r.payments, () => null, (id, d) => to.putPayment(id, d));
  if (!dryRun) await to.raiseReceiptCounter(highest);
  r.receiptCounter = highest;
  return r;
}
