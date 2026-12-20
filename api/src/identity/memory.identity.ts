import { MemoryDb, clone } from '../common/memory.db';
import { IdentityStore, Limiter, RefreshRecord, UserRecord } from './store';

export class MemoryIdentityStore implements IdentityStore {
  constructor(private readonly db: MemoryDb = new MemoryDb()) {}

  async user(id: string) { return clone(this.db.users.get(id) ?? null); }
  async userByEmail(email: string) {
    return clone([...this.db.users.values()].find((u) => u.email === email) ?? null);
  }
  async isAdmin(id: string) { return this.db.admins.has(id); }

  async createUser(user: UserRecord) {
    if (user.email && [...this.db.users.values()].some((u) => u.email === user.email)) return false;
    if (this.db.users.has(user.id)) return false;
    this.db.users.set(user.id, clone(user));
    return true;
  }

  async saveRefresh(r: RefreshRecord) { this.db.refresh.set(r.id, clone(r)); }
  async refreshByHash(hash: string) { return clone([...this.db.refresh.values()].find((r) => r.hash === hash) ?? null); }

  async rotateRefresh(oldId: string, next: RefreshRecord) {
    const old = this.db.refresh.get(oldId);
    if (!old || old.revoked) return false;
    old.revoked = true;
    this.db.refresh.set(next.id, clone(next));
    return true;
  }

  async revokeFamily(family: string) {
    for (const r of this.db.refresh.values()) if (r.family === family) r.revoked = true;
  }
}

/** Failures counted per key in a sliding window. One process only: with several API processes use a shared one. */
export class MemoryLimiter implements Limiter {
  private readonly hits = new Map<string, number[]>();
  constructor(private readonly windowMs = 15 * 60 * 1000) {}

  private recent(key: string, now: number) {
    const list = (this.hits.get(key) ?? []).filter((t) => now - t < this.windowMs);
    this.hits.set(key, list);
    return list;
  }
  allowed(key: string, now: number, max: number) { return this.recent(key, now).length < max; }
  fail(key: string, now: number) { this.recent(key, now).push(now); }
  clear(key: string) { this.hits.delete(key); }
}
