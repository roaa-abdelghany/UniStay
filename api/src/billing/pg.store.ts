import { randomUUID } from 'node:crypto';
import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { Pool, PoolClient } from 'pg';
import { BillingStore, BillingTx, Doc, UserInfo } from './store';

type Q = Pick<Pool | PoolClient, 'query'>;

const row = (r: { id: string; data: Doc }) => ({ id: r.id, ...r.data });
const listingRow = (r: { id: string; landlord_id: string; data: Doc }) => ({ id: r.id, landlordId: r.landlord_id, ...r.data });

/** The billing store on PostgreSQL. Rows a unit of work reads are locked (`for update`) until it ends. */
export class PgBillingStore implements BillingStore {
  constructor(private readonly pool: Pool) {}

  /** Connects and applies the migrations in /migrations (all are idempotent). */
  static async connect(url: string, dir = join(__dirname, '..', '..', 'migrations')): Promise<PgBillingStore> {
    const pool = new Pool({ connectionString: url, max: 10 });
    for (const file of readdirSync(dir).filter((f) => f.endsWith('.sql')).sort()) {
      await pool.query(readFileSync(join(dir, file), 'utf8'));
    }
    return new PgBillingStore(pool);
  }

  close() {
    return this.pool.end();
  }

  async tx<T>(fn: (t: BillingTx) => Promise<T>): Promise<T> {
    const c = await this.pool.connect();
    try {
      await c.query('begin');
      const result = await fn(txOf(c));
      await c.query('commit');
      return result;
    } catch (e) {
      await c.query('rollback').catch(() => undefined);
      throw e;
    } finally {
      c.release();
    }
  }

  async catalog() {
    const r = await this.pool.query('select data from billing_catalog where id = $1', ['config']);
    return r.rows[0]?.data ?? null;
  }

  async saveCatalog(c: Doc) {
    await this.pool.query('insert into billing_catalog (id, data) values ($1, $2) on conflict (id) do update set data = $2', ['config', c]);
  }

  async user(id: string): Promise<UserInfo | null> {
    const r = await this.pool.query('select id, role, name, email, phone, suspended from users where id = $1', [id]);
    return r.rows[0] ?? null;
  }

  async isAdmin(id: string) {
    return (await this.pool.query('select 1 from admins where user_id = $1', [id])).rowCount === 1;
  }

  async order(id: string) {
    const r = await this.pool.query('select id, data from orders where id = $1', [id]);
    return r.rows[0] ? row(r.rows[0]) : null;
  }

  async createOrder(order: Doc) {
    const id = randomUUID();
    await this.pool.query('insert into orders (id, landlord_id, status, created_at, data) values ($1, $2, $3, $4, $5)', [
      id, order.landlordId, order.status, order.createdAt, order,
    ]);
    return id;
  }

  async ordersOf(landlordId: string, statuses?: string[]) {
    const r = statuses
      ? await this.pool.query('select id, data from orders where landlord_id = $1 and status = any($2) order by created_at desc', [landlordId, statuses])
      : await this.pool.query('select id, data from orders where landlord_id = $1 order by created_at desc limit 200', [landlordId]);
    return r.rows.map(row);
  }

  async ordersSince(since: number, limit: number) {
    return (await this.pool.query('select id, data from orders where created_at >= $1 order by created_at desc limit $2', [since, limit])).rows.map(row);
  }

  async ordersByStatus(status: string | null, limit: number) {
    const r = status
      ? await this.pool.query('select id, data from orders where status = $1 order by created_at desc limit $2', [status, limit])
      : await this.pool.query('select id, data from orders order by created_at desc limit $1', [limit]);
    return r.rows.map(row);
  }

  async createPayment(id: string, p: Doc) {
    const r = await this.pool.query(
      'insert into payments (id, order_id, received_at, data) values ($1, $2, $3, $4) on conflict (id) do nothing',
      [id, p.orderId, p.receivedAt, p],
    );
    return r.rowCount === 1;
  }

  async patchPayment(id: string, patch: Doc) {
    await this.pool.query('update payments set data = data || $2::jsonb where id = $1', [id, JSON.stringify(patch)]);
  }

  async paymentsOf(orderId: string) {
    return (await this.pool.query('select id, data from payments where order_id = $1', [orderId])).rows.map(row);
  }

  async paymentsSince(since: number, limit: number) {
    return (await this.pool.query('select id, data from payments where received_at >= $1 order by received_at desc limit $2', [since, limit])).rows.map(row);
  }

  async listing(id: string) {
    const r = await this.pool.query('select id, landlord_id, data from listings where id = $1', [id]);
    return r.rows[0] ? listingRow(r.rows[0]) : null;
  }
}

function txOf(c: Q): BillingTx {
  return {
    async order(id) {
      const r = await c.query('select id, data from orders where id = $1 for update', [id]);
      return r.rows[0] ? row(r.rows[0]) : null;
    },
    async putOrder(id, patch) {
      await c.query(`update orders set data = data || $2::jsonb, status = coalesce($2::jsonb ->> 'status', status) where id = $1`, [
        id, JSON.stringify(patch),
      ]);
    },
    async billing(landlordId) {
      const r = await c.query('select data from landlord_billing where landlord_id = $1 for update', [landlordId]);
      return r.rows[0]?.data ?? null;
    },
    async putBilling(landlordId, patch) {
      await c.query(
        'insert into landlord_billing (landlord_id, data) values ($1, $2::jsonb) on conflict (landlord_id) do update set data = landlord_billing.data || $2::jsonb',
        [landlordId, JSON.stringify(patch)],
      );
    },
    async listing(id) {
      const r = await c.query('select id, landlord_id, data from listings where id = $1 for update', [id]);
      return r.rows[0] ? listingRow(r.rows[0]) : null;
    },
    async patchListing(id, patch, remove = []) {
      // `data - key` takes a key out of the JSON document; the keys are bound, never joined into the text.
      const params: unknown[] = [id, JSON.stringify(patch)];
      let expr = 'data || $2::jsonb';
      for (const key of remove) {
        params.push(key);
        expr = `(${expr}) - $${params.length}::text`;
      }
      await c.query(`update listings set data = ${expr} where id = $1`, params);
    },
    async putPromotion(orderId, doc) {
      await c.query(
        'insert into promotions (order_id, data) values ($1, $2::jsonb) on conflict (order_id) do update set data = promotions.data || $2::jsonb',
        [orderId, JSON.stringify(doc)],
      );
    },
    async nextReceiptNumber() {
      const r = await c.query(`insert into counters (name, n) values ('orders', 1) on conflict (name) do update set n = counters.n + 1 returning n`);
      return Number(r.rows[0].n);
    },
    async log(e) {
      await c.query('insert into admin_log (at, data) values ($1, $2::jsonb)', [e.at, JSON.stringify(e)]);
    },
  };
}
