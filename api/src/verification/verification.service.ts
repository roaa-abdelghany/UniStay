import { createHash } from 'node:crypto';
import { Inject, Injectable } from '@nestjs/common';
import { CLOCK } from '../billing/store';
import { HttpsError } from '../common/errors';
import { IDENTITY, IdentityStore } from '../identity/store';
import { PrivateFileStore } from '../storage/store';
import { PRIVATE_FILE_STORE } from '../storage/store';
import { VerificationRecord, VERIFICATION_STORE, VerificationStore } from './store';

const MAX_FILES = 400;
const RETENTION_MS = 30 * 24 * 60 * 60 * 1000;
const FLAG_LIMIT = 20;
const DECIDED = ['approved', 'resubmit', 'rejected', 'revoked', 'expired'];
const ACTIONS: Record<string, string[]> = {
  none: ['approved'],
  pending: ['approved', 'resubmit', 'rejected'],
  approved: ['revoked'],
  resubmit: ['approved', 'rejected'],
  rejected: ['approved'],
  revoked: ['approved'],
  expired: ['approved'],
};

const denied = (message = 'Only administrators can do this.') => new HttpsError('permission-denied', message);
const invalid = (message: string) => new HttpsError('invalid-argument', message);
const auth = () => new HttpsError('unauthenticated', 'Sign in first.');
const normalisePhone = (value: string) => {
  const western = value.normalize('NFKC').replace(/[\u0660-\u0669]/g, (d) => String(d.charCodeAt(0) - 0x0660))
    .replace(/[\u06f0-\u06f9]/g, (d) => String(d.charCodeAt(0) - 0x06f0));
  const written = western.replace(/[^0-9+]/g, '');
  let digits = written.replace(/\+/g, '');
  let international = written.startsWith('+');
  if (digits.startsWith('00')) { digits = digits.slice(2); international = true; }
  let egyptian: string | null = null;
  if (digits.startsWith('20') && (international || digits.length === 12)) egyptian = digits.slice(2);
  else if (digits.startsWith('0')) egyptian = digits;
  else if (!international && /^1[0-9]{9}$/.test(digits)) egyptian = digits;
  if (egyptian !== null) digits = `20${egyptian.replace(/^0+/, '')}`;
  return digits.length >= 8 && digits.length <= 15 ? digits : '';
};

const cairoDate = (millis: number) => {
  const values = new Intl.DateTimeFormat('en-US', {
    timeZone: 'Africa/Cairo', year: 'numeric', month: '2-digit', day: '2-digit',
  }).formatToParts(new Date(millis));
  const part = (type: string) => values.find((p) => p.type === type)?.value ?? '0';
  return { year: Number(part('year')), month: Number(part('month')), day: Number(part('day')) };
};

const cairoOctoberStart = (year: number) => {
  const candidate = Date.UTC(year, 9, 1) - 3 * 60 * 60 * 1000;
  return cairoDate(candidate).year === year && cairoDate(candidate).month === 10
    ? candidate
    : candidate + 60 * 60 * 1000;
};

const approvalEnd = (role: string, now: number) => {
  if (role !== 'student') return 0;
  const { year, month, day } = cairoDate(now);
  const daysLeft = (Date.UTC(year, 9, 1) - Date.UTC(year, month - 1, day)) / 86400000;
  return cairoOctoberStart(daysLeft < 60 ? year + 1 : year);
};

@Injectable()
export class VerificationService {
  constructor(
    @Inject(VERIFICATION_STORE) private readonly store: VerificationStore,
    @Inject(PRIVATE_FILE_STORE) private readonly files: PrivateFileStore,
    @Inject(IDENTITY) private readonly identity: IdentityStore,
    @Inject(CLOCK) private readonly now: () => number,
  ) {}

  private async requireUser(uid?: string) {
    if (!uid) throw auth();
    const user = await this.identity.user(uid);
    if (!user) throw auth();
    return user;
  }

  private async requireAdmin(uid?: string) {
    await this.requireUser(uid);
    if (!(await this.identity.isAdmin(uid!))) throw denied();
  }

  private async expireDue() {
    for (;;) {
      const count = await this.store.expireDue(this.now(), MAX_FILES);
      if (count < MAX_FILES) return;
    }
  }

  async own(uid?: string) {
    await this.requireUser(uid);
    return this.store.record(uid!);
  }

  async isEnforced(uid?: string) {
    await this.requireUser(uid);
    await this.expireDue();
    return this.store.enforced();
  }

  async assertCanUpload(uid: string | undefined, emailVerified: boolean) {
    if (!emailVerified) throw denied('Verify your email address first.');
    const user = await this.requireUser(uid);
    if (user.suspended) throw denied('This account is suspended.');
    if (user.role !== 'student' && user.role !== 'landlord') throw denied('This account cannot submit verification.');
    const current = await this.store.record(uid!);
    const status = current?.status ?? 'none';
    if (!['none', 'resubmit', 'rejected', 'expired'].includes(status)) {
      throw new HttpsError('failed-precondition', 'This verification cannot accept new documents.');
    }
    return user;
  }

  async submit(uid: string | undefined, emailVerified: boolean, body: any) {
    const user = await this.assertCanUpload(uid, emailVerified);
    const expectedStatus = (await this.store.record(uid!))?.status ?? 'none';
    const documents = body?.documents;
    if (!Array.isArray(documents) || documents.length < 1 || documents.length > 4
      || documents.some((path: unknown) => typeof path !== 'string')
      || new Set(documents).size !== documents.length) {
      throw invalid('Submit one to four different verification documents.');
    }
    const files = await Promise.all((documents as string[]).map(async (path) => {
      if (!/^verification_docs\/[A-Za-z0-9_-]{1,128}\/[A-Za-z0-9_-][A-Za-z0-9._-]{0,199}$/.test(path)
        || !path.startsWith(`verification_docs/${uid}/`)) throw invalid('A document does not belong to this account.');
      const file = await this.files.get(path);
      if (!file || file.ownerId !== uid || file.purpose !== 'verification' || file.sizeBytes >= 8 * 1024 * 1024) {
        throw invalid('Upload each verification document before submitting.');
      }
      return file;
    }));
    const kinds = new Set((documents as string[]).map((path) => path.split('/').pop()!.split('-')[0]));
    const complete = user.role === 'student'
      ? kinds.has('enrolment') || kinds.has('student')
      : kinds.has('national') && kinds.has('right');
    if (!complete) throw invalid('Submit the required documents for this account type.');
    const at = this.now();
    const record: VerificationRecord = {
      userId: uid!, role: user.role, status: 'pending', fullName: user.name,
      documents, note: '', submittedAt: at, reviewedAt: 0, reviewedBy: '', expiresAt: 0,
    };
    if (!(await this.store.saveSubmission(record, files.map((file) => file.path), expectedStatus))) {
      throw new HttpsError('failed-precondition', 'This verification changed. Reload it and try again.');
    }
    return record;
  }

  async adminList(uid: string | undefined, status: string | undefined, limit: number | undefined) {
    await this.requireAdmin(uid);
    await this.expireDue();
    if (status !== undefined && !['pending', 'approved', 'resubmit', 'rejected', 'revoked', 'expired'].includes(status)) {
      throw invalid('Unknown verification status.');
    }
    const n = Math.max(1, Math.min(200, Math.trunc(limit || 50)));
    return this.store.list(status ?? null, n);
  }

  async adminCounts(uid?: string) {
    await this.requireAdmin(uid);
    await this.expireDue();
    return this.store.counts();
  }

  async flags(uid: string | undefined, userId: string) {
    await this.requireAdmin(uid);
    const record = await this.store.record(userId);
    const user = await this.identity.user(userId);
    if (!record || !user) return null;
    const phone = normalisePhone(user.phone);
    const samePhone = phone
      ? (await this.identity.searchUsers(user.phone, FLAG_LIMIT + 1))
        .filter((candidate) => candidate.id !== userId && normalisePhone(candidate.phone) === phone)
        .map((candidate) => candidate.id)
      : [];
    const hashes = (await Promise.all((record.documents as string[] ?? [])
      .map((path) => this.files.get(path))))
      .filter((file) => file?.ownerId === userId && file.purpose === 'verification')
      .map((file) => file!.sha256);
    const sameDocument = await this.files.otherOwnersWithHashes([...new Set(hashes)], userId, FLAG_LIMIT + 1);
    const flags = {
      userId,
      samePhone: samePhone.slice(0, FLAG_LIMIT).sort(),
      sameDocument: sameDocument.slice(0, FLAG_LIMIT).sort(),
      samePhoneMore: samePhone.length > FLAG_LIMIT,
      sameDocumentMore: sameDocument.length > FLAG_LIMIT,
    };
    return flags.samePhone.length || flags.sameDocument.length ? flags : null;
  }

  async decide(uid: string | undefined, userId: string, body: any) {
    await this.requireAdmin(uid);
    await this.expireDue();
    const profile = await this.identity.user(userId);
    if (!profile || (profile.role !== 'student' && profile.role !== 'landlord')) {
      throw new HttpsError('not-found', 'No such account.');
    }
    const existing = await this.store.record(userId);
    const status = existing?.status ?? 'none';
    const decision = body?.status;
    if (typeof decision !== 'string' || !ACTIONS[status]?.includes(decision)) {
      throw invalid('That decision is not available for this verification.');
    }
    const note = typeof body.note === 'string' ? body.note.trim() : '';
    if (['resubmit', 'rejected', 'revoked'].includes(decision) && (note.length < 1 || note.length > 500)) {
      throw invalid('Give a reason of 1 to 500 characters.');
    }
    if (note.length > 500) throw invalid('The note is at most 500 characters.');
    const at = this.now();
    const record: VerificationRecord = {
      userId,
      role: profile.role,
      status: decision,
      fullName: existing?.fullName ?? profile.name,
      documents: existing?.documents ?? [],
      note,
      submittedAt: existing?.submittedAt ?? 0,
      reviewedAt: at,
      reviewedBy: uid,
      expiresAt: decision === 'approved' ? approvalEnd(profile.role, at) : existing?.expiresAt ?? 0,
    };
    const action = `verification_${decision}`;
    if (!(await this.store.decide(record, status, action, uid!, at))) {
      throw new HttpsError('failed-precondition', 'This verification changed. Reload it and try again.');
    }
    return record;
  }

  async setEnforced(uid: string | undefined, enforced: unknown) {
    await this.requireAdmin(uid);
    if (typeof enforced !== 'boolean') throw invalid('Say true or false.');
    await this.store.setEnforced(enforced, uid!, this.now());
    return { enforced };
  }

  async requireApprovedIfEnforced(uid: string | undefined) {
    await this.requireUser(uid);
    if (!(await this.store.enforced())) return;
    const record = await this.store.record(uid!);
    if (record?.status !== 'approved' || (Number(record.expiresAt) > 0 && Number(record.expiresAt) <= this.now())) {
      throw denied('An approved verification is required to do this.');
    }
  }

  async adminDocument(uid: string | undefined, path: string) {
    await this.requireAdmin(uid);
    const match = /^verification_docs\/([A-Za-z0-9_-]{1,128})\/[A-Za-z0-9_-][A-Za-z0-9._-]{0,199}$/.exec(path);
    if (!match) throw new HttpsError('not-found', 'No such verification document.');
    const record = await this.store.record(match[1]);
    if (!Array.isArray(record?.documents) || !record.documents.includes(path)) {
      throw new HttpsError('not-found', 'No such verification document.');
    }
    const file = await this.files.get(path);
    if (!file || file.ownerId !== record.userId || file.purpose !== 'verification') {
      throw new HttpsError('not-found', 'The verification document is missing.');
    }
    return file;
  }

  async runUpkeep(storage: { exists(path: string): Promise<boolean>; delete(path: string): Promise<void> }) {
    await this.expireDue();
    const now = this.now();
    let documentsRemoved = 0;
    for (const record of await this.store.retentionCandidates(now - RETENTION_MS, MAX_FILES)) {
      const reviewedAt = Number(record.reviewedAt) || 0;
      if (!DECIDED.includes(record.status) || reviewedAt <= 0) continue;
      const due = (await this.files.submittedBefore(record.userId, reviewedAt))
        .filter((file) => file.purpose === 'verification');
      const removed: string[] = [];
      for (const file of due) {
        try {
          if (await storage.exists(file.path)) await storage.delete(file.path);
          await this.files.remove(file.path);
          removed.push(file.path);
          documentsRemoved += 1;
        } catch (error) {
          console.error('verification document retention failed', file.path, error);
        }
      }
      const listed = (record.documents as string[] ?? []).filter((path) => removed.includes(path));
      if (listed.length) await this.store.removeDocuments(record.userId, listed);
    }
    for (const file of await this.files.unsubmittedBefore(now - RETENTION_MS, MAX_FILES)) {
      try {
        if (await storage.exists(file.path)) await storage.delete(file.path);
        await this.files.remove(file.path);
        documentsRemoved += 1;
      } catch (error) {
        console.error('unsubmitted verification document retention failed', file.path, error);
      }
    }
    return { documentsRemoved };
  }

  static sha256(bytes: Buffer) {
    return createHash('sha256').update(bytes).digest('hex');
  }
}
