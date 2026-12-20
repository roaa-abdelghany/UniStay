import { Inject, Injectable } from '@nestjs/common';
import { createHash, randomBytes, randomUUID } from 'node:crypto';
import { JWT_SECRET } from '../auth/auth';
import { signToken } from '../auth/jwt';
import { HttpsError } from '../common/errors';
import { CLOCK } from '../billing/store';
import { DUMMY_HASH, hashPassword, verifyPassword } from './password';
import { IDENTITY, IdentityStore, LIMITER, Limiter, UserRecord } from './store';

const ACCESS_SECONDS = 15 * 60;
const REFRESH_MS = 30 * 24 * 60 * 60 * 1000;
const ROLES = ['student', 'landlord'];

const sha = (s: string) => createHash('sha256').update(s).digest('hex');
const invalid = (m: string) => new HttpsError('invalid-argument', m);

export interface Session {
  accessToken: string;
  refreshToken: string;
  expiresIn: number;
  user: { id: string; role: string; name: string; email: string };
}

@Injectable()
export class AuthService {
  constructor(
    @Inject(IDENTITY) private readonly store: IdentityStore,
    @Inject(LIMITER) private readonly limiter: Limiter,
    @Inject(CLOCK) private readonly now: () => number,
    @Inject(JWT_SECRET) private readonly secret: string,
  ) {}

  async register(data: any) {
    const email = String(data?.email ?? '').trim().toLowerCase();
    const password = String(data?.password ?? '');
    const name = String(data?.name ?? '').trim();
    const role = data?.role;
    if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(email)) throw invalid('Enter a valid email address.');
    if (password.length < 10 || password.length > 128) throw invalid('The password needs 10 to 128 characters.');
    if (password.toLowerCase() === email || /^(.)\1+$/.test(password)) throw invalid('Choose a password that is harder to guess.');
    if (name.length < 2 || name.length > 60) throw invalid('Enter your name (2 to 60 characters).');
    if (!ROLES.includes(role)) throw invalid('Choose student or landlord.');
    const user: UserRecord = {
      id: randomUUID(), role, name, email, phone: '', suspended: false,
      passwordHash: await hashPassword(password), createdAt: this.now(),
    };
    if (!(await this.store.createUser(user))) throw new HttpsError('already-exists', 'An account with this email already exists.');
    return this.start(user);
  }

  async login(data: any, ip = '') {
    const email = String(data?.email ?? '').trim().toLowerCase();
    const password = String(data?.password ?? '');
    const t = this.now();
    const keys = [`email:${email}`, `ip:${ip}`];
    // Five wrong tries per email, thirty per address, in 15 minutes.
    if (!this.limiter.allowed(keys[0], t, 5) || !this.limiter.allowed(keys[1], t, 30)) {
      throw new HttpsError('resource-exhausted', 'Too many attempts. Wait a few minutes and try again.');
    }
    const user = email ? await this.store.userByEmail(email) : null;
    // Always spend the same time, whether or not the account exists.
    const good = await verifyPassword(password, user?.passwordHash ?? DUMMY_HASH);
    if (!user || !user.passwordHash || !good) {
      for (const k of keys) this.limiter.fail(k, t);
      throw new HttpsError('unauthenticated', 'Wrong email or password.');
    }
    if (user.suspended) throw new HttpsError('permission-denied', 'This account is suspended.');
    this.limiter.clear(`email:${email}`);
    return this.start(user);
  }

  /** Trades a refresh token for a new pair. A token used twice means it was copied: the whole sign-in is ended. */
  async refresh(token: unknown) {
    if (typeof token !== 'string' || token.length < 20 || token.length > 200) throw new HttpsError('unauthenticated', 'Sign in again.');
    const record = await this.store.refreshByHash(sha(token));
    if (!record) throw new HttpsError('unauthenticated', 'Sign in again.');
    if (record.revoked) {
      await this.store.revokeFamily(record.family);
      throw new HttpsError('unauthenticated', 'Sign in again.');
    }
    if (record.expiresAt <= this.now()) throw new HttpsError('unauthenticated', 'Sign in again.');
    const user = await this.store.user(record.userId);
    if (!user || user.suspended) throw new HttpsError('unauthenticated', 'Sign in again.');
    const next = this.newRefresh(user.id, record.family);
    if (!(await this.store.rotateRefresh(record.id, next.record))) {
      await this.store.revokeFamily(record.family);
      throw new HttpsError('unauthenticated', 'Sign in again.');
    }
    return this.session(user, next.token);
  }

  async logout(token: unknown) {
    if (typeof token !== 'string') return { status: 'ok' };
    const record = await this.store.refreshByHash(sha(token));
    if (record) await this.store.revokeFamily(record.family);
    return { status: 'ok' };
  }

  async me(uid: string | undefined) {
    if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.');
    const user = await this.store.user(uid);
    if (!user) throw new HttpsError('unauthenticated', 'Sign in first.');
    return { id: user.id, role: user.role, name: user.name, email: user.email, admin: await this.store.isAdmin(uid) };
  }

  // ---- tokens ----

  private newRefresh(userId: string, family: string) {
    const token = randomBytes(32).toString('base64url');
    return { token, record: { id: randomUUID(), userId, family, hash: sha(token), expiresAt: this.now() + REFRESH_MS, revoked: false } };
  }

  private async start(user: UserRecord): Promise<Session> {
    const next = this.newRefresh(user.id, randomUUID());
    await this.store.saveRefresh(next.record);
    return this.session(user, next.token);
  }

  private session(user: UserRecord, refreshToken: string): Session {
    return {
      accessToken: signToken({ sub: user.id }, this.secret, ACCESS_SECONDS, this.now()),
      refreshToken, expiresIn: ACCESS_SECONDS,
      user: { id: user.id, role: user.role, name: user.name, email: user.email },
    };
  }
}
