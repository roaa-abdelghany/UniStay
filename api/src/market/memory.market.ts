import { Doc } from '../billing/store';
import { MemoryDb, clone } from '../common/memory.db';
import { MarketStore, MarketTx } from './store';

export class MemoryMarketStore implements MarketStore {
  constructor(private readonly db: MemoryDb = new MemoryDb()) {}

  private withId = (m: Map<string, Doc>, id: string): Doc | null => (m.has(id) ? { id, ...clone(m.get(id)!) } : null);

  tx<T>(_lockKey: string, fn: (tx: MarketTx) => Promise<T>): Promise<T> {
    const db = this.db;
    const withId = this.withId;
    const run = db.queue.then(async () => {
      // Work on copies and write them back only when the whole unit succeeds.
      const b = new Map([...db.bookings].map(([k, v]) => [k, clone(v)]));
      const s = new Map([...db.stays].map(([k, v]) => [k, clone(v)]));
      const r = new Map([...db.reviews].map(([k, v]) => [k, clone(v)]));
      const l = new Map([...db.listings].map(([k, v]) => [k, clone(v)]));
      const t: MarketTx = {
        listing: async (id) => withId(l, id),
        patchListing: async (id, patch) => { if (l.has(id)) l.set(id, { ...l.get(id)!, ...clone(patch) }); },
        booking: async (id) => withId(b, id),
        insertBooking: async (doc) => { const id = `bk_${++db.seq}`; b.set(id, clone(doc)); return id; },
        patchBooking: async (id, patch) => { b.set(id, { ...b.get(id)!, ...clone(patch) }); },
        deleteBooking: async (id) => { b.delete(id); },
        activeBookingsOf: async (sid) => [...b.keys()].map((id) => withId(b, id)!).filter((x) => x.studentId === sid && ['Pending', 'Accepted'].includes(x.status)),
        acceptedAt: async (pid, date, slot, except) => [...b.keys()].filter((id) => id !== except).map((id) => withId(b, id)!)
          .filter((x) => x.propertyId === pid && x.date === date && x.timeSlot === slot && x.status === 'Accepted'),
        pendingBetween: async (x, y) => [...b.keys()].map((id) => withId(b, id)!).filter((q) => q.status === 'Pending'
          && ((q.studentId === x && q.landlordId === y) || (q.studentId === y && q.landlordId === x))),
        stay: async (id) => withId(s, id),
        putStay: async (id, doc) => { s.set(id, clone(doc)); },
        deleteStay: async (id) => { s.delete(id); },
        review: async (id) => withId(r, id),
        putReview: async (id, doc) => { r.set(id, clone(doc)); },
        deleteReview: async (id) => { r.delete(id); },
      };
      const out = await fn(t);
      const swap = (target: Map<string, Doc>, from: Map<string, Doc>) => { target.clear(); from.forEach((v, k) => target.set(k, v)); };
      swap(db.bookings, b); swap(db.stays, s); swap(db.reviews, r); swap(db.listings, l);
      return out;
    });
    db.queue = run.catch(() => undefined);
    return run;
  }

  async booking(id: string) { return this.withId(this.db.bookings, id); }
  async hasAccess(studentId: string, propertyId: string) {
    return this.db.stays.has(`${propertyId}__${studentId}`)
      || [...this.db.bookings.values()].some((b) => b.studentId === studentId && b.propertyId === propertyId && b.status === 'Accepted');
  }
  async bookingCounts() {
    const out: Record<string, number> = {};
    for (const b of this.db.bookings.values()) out[b.status] = (out[b.status] ?? 0) + 1;
    return out;
  }
  async insertReport(id: string, doc: Doc) {
    if (this.db.reports.has(id)) return false;
    this.db.reports.set(id, clone(doc));
    return true;
  }
  async report(id: string) { return this.withId(this.db.reports, id); }
  async reports(status: string | undefined, limit: number) {
    return [...this.db.reports.keys()].map((id) => this.withId(this.db.reports, id)!).filter((r) => !status || r.status === status)
      .sort((a, b) => b.createdAt - a.createdAt).slice(0, limit);
  }
  async patchReport(id: string, patch: Doc) {
    if (!this.db.reports.has(id)) return false;
    this.db.reports.set(id, { ...this.db.reports.get(id)!, ...clone(patch) });
    return true;
  }
  async bookingsOf(uid: string, limit: number) {
    return [...this.db.bookings.keys()].map((id) => this.withId(this.db.bookings, id)!)
      .filter((b) => b.studentId === uid || b.landlordId === uid)
      .sort((a, b) => (b.createdAt ?? 0) - (a.createdAt ?? 0)).slice(0, limit);
  }
  async reviewsOf(propertyId: string, limit: number) {
    return [...this.db.reviews.keys()].map((id) => this.withId(this.db.reviews, id)!)
      .filter((r) => r.propertyId === propertyId).sort((a, b) => (b.createdAt ?? 0) - (a.createdAt ?? 0)).slice(0, limit);
  }
  async addFavourite(uid: string, propertyId: string, at: number) {
    const k = `${uid}__${propertyId}`;
    if (this.db.favourites.has(k)) return false;
    this.db.favourites.set(k, { uid, propertyId, at });
    return true;
  }
  async removeFavourite(uid: string, propertyId: string) { return this.db.favourites.delete(`${uid}__${propertyId}`); }
  async favouritesOf(uid: string, limit: number) {
    return [...this.db.favourites.values()].filter((f) => f.uid === uid).sort((a, b) => b.at - a.at).slice(0, limit).map((f) => f.propertyId);
  }
}
