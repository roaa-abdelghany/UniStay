import { randomUUID } from 'node:crypto';
import { Pool } from 'pg';
import { Doc } from '../billing/store';
import { ListingStore } from './store';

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
       order by coalesce((data->>'createdAt')::bigint, 0) desc limit $1`,
      [limit],
    );
    return r.rows.map(toDoc);
  }
}
