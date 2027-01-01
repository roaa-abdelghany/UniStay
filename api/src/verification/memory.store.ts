import { MemoryDb, clone } from '../common/memory.db';
import { PrivateFileStore } from '../storage/store';
import { VerificationRecord, VerificationStore } from './store';

export class MemoryVerificationStore implements VerificationStore {
  constructor(private readonly db: MemoryDb = new MemoryDb(), private readonly files?: PrivateFileStore) {}

  private locked<T>(action: () => Promise<T>) {
    const run = this.db.queue.then(action);
    this.db.queue = run.catch(() => undefined);
    return run;
  }

  async record(userId: string) {
    return clone(this.db.verifications.get(userId) ?? null);
  }

  async list(status: string | null, limit: number) {
    return [...this.db.verifications.values()]
      .filter((record) => !status || record.status === status)
      .sort((a, b) => status === 'pending'
        ? (Number(a.submittedAt) || 0) - (Number(b.submittedAt) || 0)
        : (Number(b.submittedAt) || 0) - (Number(a.submittedAt) || 0))
      .slice(0, limit)
      .map((record) => clone(record));
  }

  async counts() {
    const counts: Record<string, number> = {};
    for (const record of this.db.verifications.values()) {
      counts[record.status] = (counts[record.status] ?? 0) + 1;
    }
    return counts;
  }

  async enforced() { return this.db.verificationEnforced; }

  saveSubmission(record: VerificationRecord, paths: string[], expectedStatus: string) {
    return this.locked(async () => {
      const current = this.db.verifications.get(record.userId)?.status ?? 'none';
      if (current !== expectedStatus || !['none', 'resubmit', 'rejected', 'expired'].includes(current)) return false;
      await this.files?.markSubmitted(record.userId, paths);
      this.db.verifications.set(record.userId, clone(record));
      return true;
    });
  }

  decide(record: VerificationRecord, expectedStatus: string, action: string, adminId: string, at: number) {
    return this.locked(async () => {
      const current = this.db.verifications.get(record.userId)?.status ?? 'none';
      if (current !== expectedStatus) return false;
      this.db.verifications.set(record.userId, clone(record));
      this.db.verificationLog.push({ adminId, action, targetId: record.userId, summary: record.fullName ?? '', createdAt: at });
      return true;
    });
  }

  async setEnforced(enforced: boolean, adminId: string, at: number) {
    this.db.verificationEnforced = enforced;
    this.db.verificationLog.push({
      adminId,
      action: enforced ? 'verification_enforced' : 'verification_not_enforced',
      targetId: 'config/verification',
      summary: '',
      createdAt: at,
    });
  }

  async expireDue(now: number, limit: number) {
    let changed = 0;
    for (const [userId, record] of this.db.verifications) {
      if (changed >= limit) break;
      if (record.status !== 'approved' || !Number(record.expiresAt) || Number(record.expiresAt) > now) continue;
      this.db.verifications.set(userId, { ...record, status: 'expired', reviewedBy: 'system' });
      changed += 1;
    }
    return changed;
  }

  async retentionCandidates(before: number, limit: number) {
    return [...this.db.verifications.values()]
      .filter((record) => ['approved', 'resubmit', 'rejected', 'revoked', 'expired'].includes(record.status)
        && Number(record.reviewedAt) > 0 && Number(record.reviewedAt) <= before
        && Array.isArray(record.documents) && record.documents.length > 0)
      .slice(0, limit)
      .map((record) => clone(record));
  }

  async removeDocuments(userId: string, paths: string[]) {
    const record = this.db.verifications.get(userId);
    if (!record) return;
    const removed = new Set(paths);
    this.db.verifications.set(userId, {
      ...record,
      documents: (record.documents as string[]).filter((path) => !removed.has(path)),
    });
  }
}
