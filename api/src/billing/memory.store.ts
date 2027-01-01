import { MemoryDb, clone } from '../common/memory.db';
import { BillingStore, BillingTx, Doc } from './store';

/**
 * The whole store in memory. Units of work run one after another (a queue), which is the isolation the
 * PostgreSQL adapter gets from row locks, so the same tests pass against both.
 */
export class MemoryBillingStore implements BillingStore {
  constructor(readonly db: MemoryDb = new MemoryDb()) {}

  /** The shared data, under the names the tests use. */
  get listings() { return this.db.listings; }
  get users() { return this.db.users; }
  get admins() { return this.db.admins; }

  readonly orders = new Map<string, Doc>();
  readonly billings = new Map<string, Doc>();
  readonly promotions = new Map<string, Doc>();
  readonly payments = new Map<string, Doc>();
  readonly adminLog: Doc[] = [];
  private catalogDoc: Doc | null = null;
  private receipts = 0;

  async tx<T>(fn: (t: BillingTx) => Promise<T>): Promise<T> {
    const run = this.db.queue.then(async () => {
      // Work on copies and publish only if `fn` finishes, so a throw leaves nothing half done.
      const orders = new Map([...this.orders].map(([k, v]) => [k, clone(v)]));
      const billings = new Map([...this.billings].map(([k, v]) => [k, clone(v)]));
      const listings = new Map([...this.listings].map(([k, v]) => [k, clone(v)]));
      const promotions = new Map([...this.promotions].map(([k, v]) => [k, clone(v)]));
      const logs: Doc[] = [];
      let receipts = this.receipts;
      const t: BillingTx = {
        order: async (id) => (orders.has(id) ? { id, ...clone(orders.get(id)!) } : null),
        putOrder: async (id, patch) => void orders.set(id, { ...(orders.get(id) ?? {}), ...clone(patch) }),
        billing: async (id) => clone(billings.get(id) ?? null),
        putBilling: async (id, patch) => void billings.set(id, { ...(billings.get(id) ?? {}), ...clone(patch) }),
        listing: async (id) => (listings.has(id) ? { id, ...clone(listings.get(id)!) } : null),
        listingsOf: async (landlordId) => [...listings].filter(([, l]) => l.landlordId === landlordId).map(([id, l]) => ({ id, ...clone(l) })),
        patchListing: async (id, patch, remove = []) => {
          const next = { ...(listings.get(id) ?? {}), ...clone(patch) };
          for (const k of remove) delete next[k];
          listings.set(id, next);
        },
        putPromotion: async (id, doc) => void promotions.set(id, { ...(promotions.get(id) ?? {}), ...clone(doc) }),
        nextReceiptNumber: async () => ++receipts,
        log: async (e) => void logs.push(clone(e)),
      };
      const result = await fn(t);
      this.orders.clear(); orders.forEach((v, k) => this.orders.set(k, v));
      this.billings.clear(); billings.forEach((v, k) => this.billings.set(k, v));
      this.listings.clear(); listings.forEach((v, k) => this.listings.set(k, v));
      this.promotions.clear(); promotions.forEach((v, k) => this.promotions.set(k, v));
      this.receipts = receipts;
      this.adminLog.push(...logs);
      return result;
    });
    this.db.queue = run.catch(() => undefined);
    return run;
  }

  async catalog() { return clone(this.catalogDoc); }
  async saveCatalog(c: Doc) { this.catalogDoc = clone(c); }
  async order(id: string): Promise<Doc | null> { return this.orders.has(id) ? { id, ...clone(this.orders.get(id)!) } : null; }
  async orderByReceiptPath(path: string): Promise<Doc | null> {
    const found = [...this.orders].find(([, order]) => order.receiptPath === path);
    return found ? { id: found[0], ...clone(found[1]) } : null;
  }

  async createOrder(order: Doc) {
    const id = `ord_${++this.db.seq}`;
    this.orders.set(id, clone(order));
    return id;
  }

  private withId(entries: Iterable<[string, Doc]>): Doc[] {
    return [...entries].map(([id, d]) => ({ id, ...clone(d) }));
  }

  async ordersOf(landlordId: string, statuses?: string[]) {
    return this.withId(this.orders).filter((o) => o.landlordId === landlordId && (!statuses || statuses.includes(o.status)))
      .sort((a, b) => b.createdAt - a.createdAt);
  }
  async ordersSince(since: number, limit: number) {
    return this.withId(this.orders).filter((o) => o.createdAt >= since).sort((a, b) => b.createdAt - a.createdAt).slice(0, limit);
  }
  async ordersByStatus(status: string | null, limit: number) {
    return this.withId(this.orders).filter((o) => !status || o.status === status).sort((a, b) => b.createdAt - a.createdAt).slice(0, limit);
  }

  async createPayment(id: string, payment: Doc) {
    if (this.payments.has(id)) return false;
    this.payments.set(id, clone(payment));
    return true;
  }
  async patchPayment(id: string, patch: Doc) {
    this.payments.set(id, { ...(this.payments.get(id) ?? {}), ...clone(patch) });
  }
  async paymentsOf(orderId: string) {
    return this.withId(this.payments).filter((p) => p.orderId === orderId);
  }
  async paymentsSince(since: number, limit: number) {
    return this.withId(this.payments).filter((p) => p.receivedAt >= since).sort((a, b) => b.receivedAt - a.receivedAt).slice(0, limit);
  }
  async listing(id: string): Promise<Doc | null> { return this.listings.has(id) ? { id, ...clone(this.listings.get(id)!) } : null; }

  async endedBoosts(now: number, limit: number) {
    return [...this.listings].filter(([, l]) => Number(l.featuredUntil) > 0 && l.featuredUntil <= now).map(([id]) => id).slice(0, limit);
  }
  async endPromotions(now: number) {
    for (const p of this.promotions.values()) if (p.status === 'active' && p.endsAt <= now) p.status = 'ended';
  }
  async billingsEndingBefore(before: number) {
    return [...this.billings].filter(([, b]) => Number(b.planEndsAt) > 0 && b.planEndsAt <= before).map(([landlordId, b]) => ({ landlordId, ...clone(b) }));
  }
  async landlordsWithListings() {
    return [...new Set([...this.listings.values()].map((l) => l.landlordId as string))];
  }
  async receiptsDue(now: number, limit: number) {
    return this.withId(this.orders).filter((o) => o.receiptDeleteAt > 0 && o.receiptDeleteAt <= now).slice(0, limit);
  }
}
