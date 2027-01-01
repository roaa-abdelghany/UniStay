import { Pool } from 'pg';
import { IdentityStore, Limiter, RefreshRecord, UserRecord } from './store';

const userOf = (r: any): UserRecord => ({
  id: r.id, role: r.role, name: r.name, email: r.email, phone: r.phone, suspended: r.suspended,
  passwordHash: r.password_hash ?? undefined, createdAt: r.created_at === null ? undefined : Number(r.created_at),
  suspensionReason: r.suspension_reason ?? undefined, suspensionAdminId: r.suspension_admin_id ?? undefined,
  suspendedAt: r.suspended_at === null || r.suspended_at === undefined ? undefined : Number(r.suspended_at),
});
const refreshOf = (r: any): RefreshRecord => ({
  id: r.id, userId: r.user_id, family: r.family, hash: r.hash, expiresAt: Number(r.expires_at), revoked: r.revoked,
});

const COLS = 'id, role, name, email, phone, suspended, password_hash, created_at, suspension_reason, suspension_admin_id, suspended_at';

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

  async putUser(u: UserRecord) {
    try {
      const r = await this.pool.query(
        `insert into users (id, role, name, email, phone, suspended, password_hash, created_at)
         values ($1, $2, $3, $4, $5, $6, $7, $8)
         on conflict (id) do update set role = excluded.role, name = excluded.name, email = excluded.email,
           phone = excluded.phone, suspended = excluded.suspended
         returning (xmax = 0) as created`,
        [u.id, u.role, u.name, u.email, u.phone, u.suspended, u.passwordHash ?? null, u.createdAt ?? Date.now()],
      );
      return r.rows[0].created ? ('created' as const) : ('updated' as const);
    } catch (e: any) {
      if (e?.code === '23505') return 'email-taken' as const;
      throw e;
    }
  }
  async addAdmin(id: string) { await this.pool.query('insert into admins (user_id) values ($1) on conflict do nothing', [id]); }
  async searchUsers(q: string, limit: number) {
    const like = `%${q.trim().toLowerCase().replace(/[\\%_]/g, (c) => `\\${c}`)}%`;
    const r = await this.pool.query(
      `select ${COLS} from users where lower(name) like $1 or lower(email) like $1 or phone like $1 order by coalesce(created_at, 0) desc limit $2`, [like, limit]);
    return r.rows.map(userOf);
  }
  async setSuspended(id: string, suspended: boolean, details?: { reason: string; adminId: string; at: number }) {
    const r = suspended
      ? await this.pool.query(
          `update users set suspended = true, suspension_reason = $2, suspension_admin_id = $3, suspended_at = $4
           where id = $1`,
          [id, details?.reason ?? '', details?.adminId ?? '', details?.at ?? Date.now()],
        )
      : await this.pool.query(
          `update users set suspended = false, suspension_reason = null, suspension_admin_id = null, suspended_at = null
           where id = $1`,
          [id],
        );
    return r.rowCount === 1;
  }
  async userCounts() {
    const r = (await this.pool.query(
      `select count(*) filter (where role = 'student') as s, count(*) filter (where role = 'landlord') as l, count(*) filter (where suspended) as x from users`)).rows[0];
    const a = (await this.pool.query('select count(*) as n from admins')).rows[0];
    return { student: Number(r.s), landlord: Number(r.l), admin: Number(a.n), suspended: Number(r.x) };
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
