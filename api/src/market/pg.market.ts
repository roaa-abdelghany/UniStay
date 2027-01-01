import { randomUUID } from 'node:crypto';
import { Pool, PoolClient } from 'pg';
import { Doc } from '../billing/store';
import { MarketStore, MarketTx } from './store';

const bk = (r: any): Doc => ({ id: r.id, studentId: r.student_id, landlordId: r.landlord_id, propertyId: r.property_id, ...r.data, status: r.status });
const rv = (r: any): Doc => ({ id: r.id, propertyId: r.property_id, userId: r.user_id, ...r.data });
const without = (d: Doc, ...keys: string[]) => Object.fromEntries(Object.entries(d).filter(([k]) => !keys.includes(k)));

class PgTx implements MarketTx {
  constructor(private readonly c: PoolClient) {}
  private q = (sql: string, args: unknown[] = []) => this.c.query(sql, args);

  async listing(id: string) {
    const r = await this.q('select id, landlord_id, data from listings where id = $1', [id]);
    return r.rows[0] ? { id: r.rows[0].id, landlordId: r.rows[0].landlord_id, ...r.rows[0].data } : null;
  }
  async patchListing(id: string, patch: Doc) {
    await this.q('update listings set data = data || $2::jsonb where id = $1', [id, JSON.stringify(without(patch, 'landlordId', 'id'))]);
  }
  async booking(id: string) {
    const r = await this.q('select * from bookings where id = $1', [id]);
    return r.rows[0] ? bk(r.rows[0]) : null;
  }
  async insertBooking(doc: Doc) {
    const id = randomUUID();
    await this.q('insert into bookings (id, student_id, landlord_id, property_id, status, data) values ($1,$2,$3,$4,$5,$6::jsonb)',
      [id, doc.studentId, doc.landlordId, doc.propertyId, doc.status, JSON.stringify(without(doc, 'studentId', 'landlordId', 'propertyId', 'id', 'status'))]);
    return id;
  }
  async patchBooking(id: string, patch: Doc) {
    const { status, ...rest } = without(patch, 'studentId', 'landlordId', 'propertyId', 'id') as Doc;
    await this.q('update bookings set data = data || $2::jsonb, status = coalesce($3, status) where id = $1', [id, JSON.stringify(rest), status ?? null]);
  }
  async deleteBooking(id: string) { await this.q('delete from bookings where id = $1', [id]); }
  async activeBookingsOf(studentId: string) {
    return (await this.q(`select * from bookings where student_id = $1 and status in ('Pending','Accepted')`, [studentId])).rows.map(bk);
  }
  async acceptedAt(propertyId: string, date: string, timeSlot: string, exceptId: string) {
    return (await this.q(
      `select * from bookings where property_id = $1 and status = 'Accepted' and data->>'date' = $2 and data->>'timeSlot' = $3 and id <> $4`,
      [propertyId, date, timeSlot, exceptId])).rows.map(bk);
  }
  async pendingBetween(a: string, b: string) {
    return (await this.q(`select * from bookings where status = 'Pending' and ((student_id = $1 and landlord_id = $2) or (student_id = $2 and landlord_id = $1))`, [a, b])).rows.map(bk);
  }
  async stay(id: string) {
    const r = await this.q('select id, data from stays where id = $1', [id]);
    return r.rows[0] ? { id, ...r.rows[0].data } : null;
  }
  async putStay(id: string, doc: Doc) {
    await this.q('insert into stays (id, data) values ($1, $2::jsonb) on conflict (id) do update set data = excluded.data', [id, JSON.stringify(without(doc, 'id'))]);
  }
  async deleteStay(id: string) { await this.q('delete from stays where id = $1', [id]); }
  async review(id: string) {
    const r = await this.q('select * from reviews where id = $1', [id]);
    return r.rows[0] ? rv(r.rows[0]) : null;
  }
  async putReview(id: string, doc: Doc) {
    await this.q('insert into reviews (id, property_id, user_id, data) values ($1,$2,$3,$4::jsonb) on conflict (id) do update set data = excluded.data',
      [id, doc.propertyId, doc.userId, JSON.stringify(without(doc, 'propertyId', 'userId', 'id'))]);
  }
  async deleteReview(id: string) { await this.q('delete from reviews where id = $1', [id]); }
}

export class PgMarketStore implements MarketStore {
  constructor(private readonly pool: Pool) {}

  async tx<T>(lockKey: string, fn: (tx: MarketTx) => Promise<T>): Promise<T> {
    const c = await this.pool.connect();
    try {
      await c.query('begin');
      // Work on the same key (a booking, a listing) never overlaps; the lock ends with the transaction.
      await c.query('select pg_advisory_xact_lock(hashtext($1))', [lockKey]);
      const out = await fn(new PgTx(c));
      await c.query('commit');
      return out;
    } catch (e) {
      await c.query('rollback').catch(() => undefined);
      throw e;
    } finally {
      c.release();
    }
  }

  async booking(id: string) {
    const r = await this.pool.query('select * from bookings where id = $1', [id]);
    return r.rows[0] ? bk(r.rows[0]) : null;
  }
  async hasAccess(studentId: string, propertyId: string) {
    const r = await this.pool.query(
      `select 1 from bookings where student_id = $1 and property_id = $2 and status = 'Accepted'
       union all select 1 from stays where id = $3 limit 1`, [studentId, propertyId, `${propertyId}__${studentId}`]);
    return r.rowCount === 1;
  }
  async bookingCounts() {
    const out: Record<string, number> = {};
    for (const r of (await this.pool.query('select status, count(*) as n from bookings group by status')).rows) out[r.status] = Number(r.n);
    return out;
  }
  async insertReport(id: string, doc: Doc) {
    const { propertyId, status, createdAt, ...rest } = doc;
    return (await this.pool.query('insert into reports (id, property_id, status, created_at, data) values ($1,$2,$3,$4,$5::jsonb) on conflict do nothing',
      [id, propertyId, status, createdAt, JSON.stringify(rest)])).rowCount === 1;
  }
  private rp = (r: any): Doc => ({ id: r.id, propertyId: r.property_id, status: r.status, createdAt: Number(r.created_at), ...r.data });
  async report(id: string) { const r = await this.pool.query('select * from reports where id = $1', [id]); return r.rows[0] ? this.rp(r.rows[0]) : null; }
  async reports(status: string | undefined, limit: number) {
    return (await this.pool.query('select * from reports where ($1::text is null or status = $1) order by created_at desc limit $2', [status ?? null, limit])).rows.map(this.rp);
  }
  async patchReport(id: string, patch: Doc) {
    const { status, ...rest } = patch;
    return (await this.pool.query('update reports set data = data || $2::jsonb, status = coalesce($3, status) where id = $1', [id, JSON.stringify(rest), status ?? null])).rowCount === 1;
  }
  async bookingsOf(uid: string, limit: number) {
    return (await this.pool.query(
      `select * from bookings where student_id = $1 or landlord_id = $1 order by coalesce((data->>'createdAt')::bigint, 0) desc limit $2`, [uid, limit])).rows.map(bk);
  }
  async reviewsOf(propertyId: string, limit: number) {
    return (await this.pool.query(
      `select * from reviews where property_id = $1 order by coalesce((data->>'createdAt')::bigint, 0) desc limit $2`, [propertyId, limit])).rows.map(rv);
  }
  async addFavourite(uid: string, propertyId: string, at: number) {
    const r = await this.pool.query('insert into favourites (user_id, property_id, at) values ($1,$2,$3) on conflict do nothing', [uid, propertyId, at]);
    return r.rowCount === 1;
  }
  async removeFavourite(uid: string, propertyId: string) {
    return (await this.pool.query('delete from favourites where user_id = $1 and property_id = $2', [uid, propertyId])).rowCount === 1;
  }
  async favouritesOf(uid: string, limit: number) {
    return (await this.pool.query('select property_id from favourites where user_id = $1 order by at desc limit $2', [uid, limit])).rows.map((r) => r.property_id);
  }
}
