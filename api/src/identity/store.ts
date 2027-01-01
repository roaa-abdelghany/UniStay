// The accounts port: who a person is, whether they are an administrator, and their sign-in sessions.
// memory.identity.ts and pg.identity.ts implement it; test/identity.contract.spec.ts runs the same checks on both.

export interface UserInfo {
  id: string;
  role: string;
  name: string;
  email: string;
  phone: string;
  suspended: boolean;
}

export interface UserRecord extends UserInfo {
  /** `scrypt$N$r$p$salt$hash`, or absent for accounts made before sign-in existed. */
  passwordHash?: string;
  createdAt?: number;
  suspensionReason?: string;
  suspensionAdminId?: string;
  suspendedAt?: number;
}

export interface RefreshRecord {
  id: string;
  userId: string;
  /** All the tokens that came from one sign-in. Reusing a spent one revokes the whole family. */
  family: string;
  /** SHA-256 of the token; the token itself is never stored. */
  hash: string;
  expiresAt: number;
  revoked: boolean;
}

export interface IdentityStore {
  user(id: string): Promise<UserRecord | null>;
  userByEmail(email: string): Promise<UserRecord | null>;
  isAdmin(id: string): Promise<boolean>;
  /** False when the email is already taken (the check and the insert are one step). */
  createUser(user: UserRecord): Promise<boolean>;
  /** Adds or updates an account by id (keeps its password hash); `email-taken` when another account has the email. Used by the data copy. */
  putUser(user: UserRecord): Promise<'created' | 'updated' | 'email-taken'>;
  addAdmin(id: string): Promise<void>;
  /** Accounts whose name, email, or phone contains `q` (any when empty), newest first. */
  searchUsers(q: string, limit: number): Promise<UserRecord[]>;
  setSuspended(
    id: string,
    suspended: boolean,
    details?: { reason: string; adminId: string; at: number },
  ): Promise<boolean>;
  userCounts(): Promise<{ student: number; landlord: number; admin: number; suspended: number }>;
  saveRefresh(r: RefreshRecord): Promise<void>;
  refreshByHash(hash: string): Promise<RefreshRecord | null>;
  /** Spends `oldId` and stores `next` together; false when `oldId` was already spent. */
  rotateRefresh(oldId: string, next: RefreshRecord): Promise<boolean>;
  revokeFamily(family: string): Promise<void>;
}

/** Counts failures so that guessing passwords is slow. */
export interface Limiter {
  /** True when `key` may try; counts nothing. */
  allowed(key: string, now: number, max: number): boolean;
  fail(key: string, now: number): void;
  clear(key: string): void;
}

export const IDENTITY = Symbol('IDENTITY');
export const LIMITER = Symbol('LIMITER');
