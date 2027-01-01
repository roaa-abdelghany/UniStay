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

  async putUser(user: UserRecord) {
    if (user.email && [...this.db.users.values()].some((u) => u.email === user.email && u.id !== user.id)) return 'email-taken' as const;
    const old = this.db.users.get(user.id);
    this.db.users.set(user.id, { ...clone(user), passwordHash: old?.passwordHash ?? user.passwordHash, createdAt: old?.createdAt ?? user.createdAt });
    return old ? ('updated' as const) : ('created' as const);
  }
  async addAdmin(id: string) { this.db.admins.add(id); }
  async searchUsers(q: string, limit: number) {
    const n = q.trim().toLowerCase();
    return [...this.db.users.values()].filter((u) =>
      !n || u.name.toLowerCase().includes(n) || u.email.toLowerCase().includes(n) || u.phone.toLowerCase().includes(n))
      .sort((a, b) => (b.createdAt ?? 0) - (a.createdAt ?? 0)).slice(0, limit).map((u) => clone(u));
  }
  async setSuspended(id: string, suspended: boolean, details?: { reason: string; adminId: string; at: number }) {
    const u = this.db.users.get(id);
    if (!u) return false;
    u.suspended = suspended;
    if (suspended && details) {
      u.suspensionReason = details.reason;
      u.suspensionAdminId = details.adminId;
      u.suspendedAt = details.at;
    } else {
      delete u.suspensionReason;
      delete u.suspensionAdminId;
      delete u.suspendedAt;
    }
    return true;
  }
  async userCounts() {
    const us = [...this.db.users.values()];
    return { student: us.filter((u) => u.role === 'student').length, landlord: us.filter((u) => u.role === 'landlord').length, admin: this.db.admins.size, suspended: us.filter((u) => u.suspended).length };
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
