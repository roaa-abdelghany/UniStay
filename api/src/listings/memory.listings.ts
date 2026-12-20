import { MemoryDb, clone } from '../common/memory.db';
import { Doc } from '../billing/store';
import { ListingStore } from './store';

export class MemoryListingStore implements ListingStore {
  constructor(private readonly db: MemoryDb = new MemoryDb()) {}

  private row(id: string): Doc { return { id, ...clone(this.db.listings.get(id)!) }; }

  async create(doc: Doc) {
    const id = `lst_${++this.db.seq}`;
    this.db.listings.set(id, clone(doc));
    return id;
  }
  async get(id: string): Promise<Doc | null> { return this.db.listings.has(id) ? this.row(id) : null; }
  async update(id: string, patch: Doc) {
    const l = this.db.listings.get(id);
    if (!l) return false;
    const { landlordId: _owner, ...rest } = clone(patch);
    this.db.listings.set(id, { ...l, ...rest });
    return true;
  }
  async put(id: string, doc: Doc) { this.db.listings.set(id, clone(doc)); }
  async addView(id: string, uid: string) {
    const l = this.db.listings.get(id);
    const key = `${id}__${uid}`;
    if (!l || this.db.views.has(key)) return false;
    this.db.views.add(key);
    l.views = (Number(l.views) || 0) + 1;
    return true;
  }
  async counts() {
    const all = [...this.db.listings.values()];
    return { total: all.length, hidden: all.filter((l) => l.hidden === true).length, paused: all.filter((l) => l.paused === true).length, featured: all.filter((l) => l.featured === true).length };
  }
  async remove(id: string) { return this.db.listings.delete(id); }
  async byLandlord(landlordId: string) {
    return [...this.db.listings.keys()].filter((id) => this.db.listings.get(id)!.landlordId === landlordId).map((id) => this.row(id));
  }
  async live(limit: number) {
    return [...this.db.listings.keys()].map((id) => this.row(id))
      .filter((l) => l.hidden !== true && l.paused !== true && l.pausedByOwner !== true)
      .sort((a, b) => (b.createdAt ?? 0) - (a.createdAt ?? 0)).slice(0, limit);
  }
}
