import { Pool } from 'pg';
import { HttpsError } from '../common/errors';
import { VerificationRecord, VerificationStore } from './store';

const recordOf = (row: any): VerificationRecord => ({ userId: row.user_id, ...row.data });

export class PgVerificationStore implements VerificationStore {
  constructor(private readonly pool: Pool) {}

  async record(userId: string) {
    const row = (await this.pool.query('select user_id, data from verifications where user_id = $1', [userId])).rows[0];
    return row ? recordOf(row) : null;
  }

  async list(status: string | null, limit: number) {
    const result = status
      ? await this.pool.query(
          `select user_id, data from verifications where status = $1
           order by case when status = 'pending' then submitted_at end asc, submitted_at desc limit $2`,
          [status, limit],
        )
      : await this.pool.query('select user_id, data from verifications order by submitted_at desc limit $1', [limit]);
    return result.rows.map(recordOf);
  }

  async counts() {
    const rows = await this.pool.query('select status, count(*) as n from verifications group by status');
    return Object.fromEntries(rows.rows.map((row) => [row.status, Number(row.n)]));
  }

  async enforced() {
    const row = (await this.pool.query(`select enforced from verification_config where id = 'config'`)).rows[0];
    return row?.enforced === true;
  }

  async saveSubmission(record: VerificationRecord, paths: string[], expectedStatus: string) {
    const client = await this.pool.connect();
    try {
      await client.query('begin');
      const current = (await client.query('select status from verifications where user_id = $1 for update', [record.userId])).rows[0]?.status ?? 'none';
      if (current !== expectedStatus || !['none', 'resubmit', 'rejected', 'expired'].includes(current)) {
        await client.query('rollback');
        return false;
      }
      if (paths.length) {
        const linked = await client.query(
          `update private_files set submitted = true
           where owner_id = $1 and purpose = 'verification' and path = any($2::text[]) returning path`,
          [record.userId, paths],
        );
        if (linked.rowCount !== paths.length) {
          await client.query('rollback');
          return false;
        }
      }
      await client.query(
        `insert into verifications (user_id, status, submitted_at, expires_at, data)
         values ($1, $2, $3, $4, $5::jsonb)
         on conflict (user_id) do update set status = excluded.status, submitted_at = excluded.submitted_at,
           expires_at = excluded.expires_at, data = excluded.data`,
        [record.userId, record.status, record.submittedAt, record.expiresAt ?? 0, JSON.stringify(record)],
      );
      await client.query('commit');
      return true;
    } catch (error) {
      await client.query('rollback').catch(() => undefined);
      throw error;
    } finally {
      client.release();
    }
  }

  async decide(record: VerificationRecord, expectedStatus: string, action: string, adminId: string, at: number) {
    const client = await this.pool.connect();
    try {
      await client.query('begin');
      const current = (await client.query('select status from verifications where user_id = $1 for update', [record.userId])).rows[0]?.status ?? 'none';
      if (current !== expectedStatus) {
        await client.query('rollback');
        return false;
      }
      await client.query(
        `insert into verifications (user_id, status, submitted_at, expires_at, data)
         values ($1, $2, $3, $4, $5::jsonb)
         on conflict (user_id) do update set status = excluded.status, submitted_at = excluded.submitted_at,
           expires_at = excluded.expires_at, data = excluded.data`,
        [record.userId, record.status, record.submittedAt, record.expiresAt ?? 0, JSON.stringify(record)],
      );
      await client.query(
        'insert into verification_log (admin_id, action, target_id, summary, created_at) values ($1,$2,$3,$4,$5)',
        [adminId, action, record.userId, record.fullName ?? '', at],
      );
      await client.query('commit');
      return true;
    } catch (error) {
      await client.query('rollback').catch(() => undefined);
      throw error;
    } finally {
      client.release();
    }
  }

  async setEnforced(enforced: boolean, adminId: string, at: number) {
    const client = await this.pool.connect();
    try {
      await client.query('begin');
      await client.query(
        `insert into verification_config (id, enforced) values ('config', $1)
         on conflict (id) do update set enforced = excluded.enforced`,
        [enforced],
      );
      await client.query(
        'insert into verification_log (admin_id, action, target_id, created_at) values ($1,$2,$3,$4)',
        [adminId, enforced ? 'verification_enforced' : 'verification_not_enforced', 'config/verification', at],
      );
      await client.query('commit');
    } catch (error) {
      await client.query('rollback').catch(() => undefined);
      throw error;
    } finally {
      client.release();
    }
  }

  async expireDue(now: number, limit: number) {
    const result = await this.pool.query(
      `with due as (
         select user_id from verifications
         where status = 'approved' and expires_at > 0 and expires_at <= $1
         order by expires_at limit $2 for update skip locked
       )
       update verifications v set status = 'expired', data = v.data || '{"status":"expired","reviewedBy":"system"}'::jsonb
       from due where v.user_id = due.user_id and v.status = 'approved'`,
      [now, limit],
    );
    return result.rowCount ?? 0;
  }

  async retentionCandidates(before: number, limit: number) {
    const result = await this.pool.query(
      `select user_id, data from verifications
       where status in ('approved','resubmit','rejected','revoked','expired')
         and coalesce((data->>'reviewedAt')::bigint, 0) > 0
         and (data->>'reviewedAt')::bigint <= $1
         and jsonb_array_length(coalesce(data->'documents', '[]'::jsonb)) > 0
       order by (data->>'reviewedAt')::bigint limit $2`,
      [before, limit],
    );
    return result.rows.map(recordOf);
  }

  async removeDocuments(userId: string, paths: string[]) {
    await this.pool.query(
      `update verifications set data = jsonb_set(
         data, '{documents}',
         coalesce((select jsonb_agg(to_jsonb(item.value))
                   from jsonb_array_elements_text(data->'documents') as item(value)
                   where item.value <> all($2::text[])), '[]'::jsonb))
       where user_id = $1`,
      [userId, paths],
    );
  }
}
