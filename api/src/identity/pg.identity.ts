import { Pool } from 'pg';
import { IdentityStore, Limiter, RefreshRecord, UserRecord } from './store';

const userOf = (r: any): UserRecord => ({
  id: r.id, role: r.role, name: r.name, email: r.email, phone: r.phone, suspended: r.suspended,
  passwordHash: r.password_hash ?? undefined, createdAt: r.created_at === null ? undefined : Number(r.created_at),
});
const refreshOf = (r: any): RefreshRecord => ({
  id: r.id, userId: r.user_id, family: r.family, hash: r.hash, expiresAt: Number(r.expires_at), revoked: r.revoked,
});

const COLS = 'id, role, name, email, phone, suspended, password_hash, created_at';

export class PgIdentityStore implements IdentityStore {
  constructor(private readonly pool: Pool) {}

  async user(id: string) {
    const r = await this.pool.query(`select ${COLS} from users where id = $1`, [id]);
    return r.rows[0] ? userOf(r.rows[0]) : null;
  }

  async userByEmail(email: string) {
    const r = await this.pool.query(`select ${COLS} from users where email = $1`, [email]);
    return r.rows[0] ? userOf(r.rows[0]) : null;
  }

  async isAdmin(id: string) {
    return (await this.pool.query('select 1 from admins where user_id = $1', [id])).rowCount === 1;
  }

  async createUser(u: UserRecord) {
    const r = await this.pool.query(
      `insert into users (id, role, name, email, phone, suspended, password_hash, created_at)
       values ($1, $2, $3, $4, $5, $6, $7, $8) on conflict do nothing`,
      [u.id, u.role, u.name, u.email, u.phone, u.suspended, u.passwordHash ?? null, u.createdAt ?? Date.now()],
    );
    return r.rowCount === 1;
  }

  async saveRefresh(r: RefreshRecord) {
    await this.pool.query(
      'insert into refresh_tokens (id, user_id, family, hash, expires_at, revoked) values ($1, $2, $3, $4, $5, $6)',
      [r.id, r.userId, r.family, r.hash, r.expiresAt, r.revoked],
    );
  }

  async refreshByHash(hash: string) {
    const r = await this.pool.query('select * from refresh_tokens where hash = $1', [hash]);
    return r.rows[0] ? refreshOf(r.rows[0]) : null;
  }

  async rotateRefresh(oldId: string, next: RefreshRecord) {
    const c = await this.pool.connect();
    try {
      await c.query('begin');
      // Only one caller can flip a token from unspent to spent; the other gets no row and fails.
      const spent = await c.query('update refresh_tokens set revoked = true where id = $1 and revoked = false', [oldId]);
      if (spent.rowCount !== 1) {
        await c.query('rollback');
        return false;
      }
      await c.query(
        'insert into refresh_tokens (id, user_id, family, hash, expires_at, revoked) values ($1, $2, $3, $4, $5, false)',
        [next.id, next.userId, next.family, next.hash, next.expiresAt],
      );
      await c.query('commit');
      return true;
    } catch (e) {
      await c.query('rollback').catch(() => undefined);
      throw e;
    } finally {
      c.release();
    }
  }

  async revokeFamily(family: string) {
    await this.pool.query('update refresh_tokens set revoked = true where family = $1', [family]);
  }
}

export type { Limiter };
