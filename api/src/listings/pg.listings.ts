import { randomUUID } from 'node:crypto';
import { Pool } from 'pg';
import { Doc } from '../billing/store';
import { ListingStore, StatField } from './store';

const toDoc = (r: { id: string; landlord_id: string; data: Doc }) => ({ id: r.id, landlordId: r.landlord_id, ...r.data });

export class PgListingStore implements ListingStore {
  constructor(private readonly pool: Pool) {}

  async create(doc: Doc) {
    const id = randomUUID();
    const { landlordId, ...rest } = doc;
    await this.pool.query('insert into listings (id, landlord_id, data) values ($1, $2, $3::jsonb)', [id, landlordId, JSON.stringify(rest)]);
    return id;
  }

  async get(id: string) {
    const r = await this.pool.query('select id, landlord_id, data from listings where id = $1', [id]);
    return r.rows[0] ? toDoc(r.rows[0]) : null;
  }

  async update(id: string, patch: Doc) {
    const { landlordId: _ignored, ...rest } = patch;
    const r = await this.pool.query('update listings set data = data || $2::jsonb where id = $1', [id, JSON.stringify(rest)]);
    return r.rowCount === 1;
  }
  async setInspection(
    id: string,
    expected: { title: string; address: string; university: string; lat: number | null; lng: number | null },
    inspection: Doc | null,
  ) {
    const c = await this.pool.connect();
    try {
      await c.query('begin');
      const current = await c.query('select data from listings where id = $1 for update', [id]);
      if (!current.rows[0]) {
        await c.query('rollback');
        return 'missing' as const;
      }
      const data = current.rows[0].data as Doc;
      if (['title', 'address', 'university'].some((key) => data[key] !== expected[key as keyof typeof expected]) ||
        (data.lat ?? null) !== expected.lat || (data.lng ?? null) !== expected.lng) {
        await c.query('rollback');
        return 'changed' as const;
      }
      const updated = inspection
        ? await c.query('update listings set data = data || $2::jsonb where id = $1', [id, JSON.stringify({ inspection })])
        : await c.query("update listings set data = data - 'inspection' where id = $1", [id]);
      await c.query('commit');
      return updated.rowCount === 1 ? 'updated' as const : 'missing' as const;
    } catch (e) {
      await c.query('rollback').catch(() => undefined);
      throw e;
    } finally {
      c.release();
    }
  }

  async put(id: string, doc: Doc) {
    const { landlordId, id: _id, ...rest } = doc;
    await this.pool.query(
      `insert into listings (id, landlord_id, data) values ($1, $2, $3::jsonb)
       on conflict (id) do update set landlord_id = excluded.landlord_id, data = excluded.data`,
      [id, landlordId, JSON.stringify(rest)]);
  }
  async addView(id: string, uid: string) {
    const c = await this.pool.connect();
    try {
      await c.query('begin');
      const seen = await c.query('insert into listing_views (property_id, user_id) values ($1, $2) on conflict do nothing', [id, uid]);
      let done = false;
      if (seen.rowCount === 1) {
        const r = await c.query(`update listings set data = jsonb_set(data, '{views}', to_jsonb(coalesce((data->>'views')::int, 0) + 1)) where id = $1`, [id]);
        done = r.rowCount === 1;
      }
      await c.query(done ? 'commit' : 'rollback');
      return done;
    } catch (e) {
      await c.query('rollback').catch(() => undefined);
      throw e;
    } finally {
      c.release();
    }
  }
  async bumpStat(listingId: string, day: number, field: StatField) {
    if (!['views', 'saves', 'requests', 'accepted'].includes(field)) throw new Error('unknown number');
    await this.pool.query(
      `insert into listing_daily_stats (listing_id, day, ${field}) values ($1, $2, 1)
       on conflict (listing_id, day) do update set ${field} = listing_daily_stats.${field} + 1`, [listingId, day]);
  }
  async dailyStats(listingId: string, fromDay: number, limit: number) {
    return (await this.pool.query('select day, views, saves, requests, accepted from listing_daily_stats where listing_id = $1 and day >= $2 order by day limit $3', [listingId, fromDay, limit])).rows;
  }
  async page(offset: number, limit: number) {
    const total = Number((await this.pool.query('select count(*) as n from listings')).rows[0].n);
    const r = await this.pool.query(
      `select id, landlord_id, data from listings
       order by coalesce(data->>'featured', 'false') = 'true' desc, coalesce((data->>'createdAt')::bigint, 0) desc offset $1 limit $2`, [offset, limit]);
    return { total, items: r.rows.map(toDoc) };
  }
  async counts() {
    const r = (await this.pool.query(
      `select count(*) as total,
              count(*) filter (where data->>'hidden' = 'true') as hidden,
              count(*) filter (where data->>'paused' = 'true') as paused,
              count(*) filter (where data->>'featured' = 'true') as featured from listings`)).rows[0];
    return { total: Number(r.total), hidden: Number(r.hidden), paused: Number(r.paused), featured: Number(r.featured) };
  }
  async remove(id: string) {
    return (await this.pool.query('delete from listings where id = $1', [id])).rowCount === 1;
  }

  async byLandlord(landlordId: string) {
    return (await this.pool.query('select id, landlord_id, data from listings where landlord_id = $1', [landlordId])).rows.map(toDoc);
  }

  async live(limit: number) {
    const r = await this.pool.query(
      `select id, landlord_id, data from listings
       where coalesce(data->>'hidden', 'false') <> 'true' and coalesce(data->>'paused', 'false') <> 'true'
         and coalesce(data->>'pausedByOwner', 'false') <> 'true'
       order by coalesce((data->>'createdAt')::bigint, 0) desc limit $1`,
      [limit],
    );
    return r.rows.map(toDoc);
  }
}
