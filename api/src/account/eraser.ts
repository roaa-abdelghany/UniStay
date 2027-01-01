import { Pool } from 'pg';
import { MemoryDb } from '../common/memory.db';

export const ERASER = Symbol('ERASER');

/**
 * Removes a person's data when their account is deleted. Their own listings, saved places, reviews (the listing's
 * rating is recounted), tickets, blocks, reports and requests go; a bed their accepted move-in held is given back;
 * requests on their listings end. Messages stay with the other person, without the name. Payment records stay (books).
 */
export interface Eraser {
  erase(uid: string): Promise<void>;
}

const rated = (l: Record<string, any>, stars: number) => {
  const count = Math.max(0, (Number(l.reviewCount) || 0) - 1);
  const rating = count === 0 ? 0 : Math.round((((Number(l.rating) || 0) * (count + 1) - stars) / count) * 100) / 100;
  return { rating, reviewCount: count };
};

export class MemoryEraser implements Eraser {
  constructor(
    private readonly db: MemoryDb,
    private readonly billings?: Map<string, unknown>,
    private readonly orders?: Map<string, Record<string, any>>,
  ) {}

  async erase(uid: string) {
    const db = this.db;
    const drop = (m: Map<string, any>, hit: (v: any, k: string) => boolean) => { for (const [k, v] of [...m]) if (hit(v, k)) m.delete(k); };
    const mine = new Set([...db.listings].filter(([, l]) => l.landlordId === uid).map(([id]) => id));
    for (const [id, b] of db.bookings) {
      if (b.studentId === uid) {
        const l = db.listings.get(b.propertyId);
        if (l && b.bedTaken === true) db.listings.set(b.propertyId, { ...l, availableBeds: (Number(l.availableBeds) || 0) + 1 });
        db.bookings.delete(id);
      } else if (b.landlordId === uid && (b.status === 'Pending' || b.status === 'Accepted')) {
        db.bookings.set(id, { ...b, status: 'Cancelled', updatedBy: 'system' });
      }
    }
    for (const [id, r] of db.reviews) {
      if (r.userId !== uid) continue;
      const l = db.listings.get(r.propertyId);
      if (l) db.listings.set(r.propertyId, { ...l, ...rated(l, Number(r.rating) || 0) });
      db.reviews.delete(id);
    }
    drop(db.listings, (_, k) => mine.has(k));
    drop(db.dailyStats, (v) => mine.has(v.listingId));
    drop(db.stays, (v, k) => k.endsWith(`__${uid}`) || mine.has(v.propertyId));
    drop(db.favourites, (v) => v.uid === uid || mine.has(v.propertyId));
    const tickets = new Set([...db.tickets].filter(([, t]) => t.userId === uid).map(([id]) => id));
    drop(db.tickets, (_, k) => tickets.has(k));
    drop(db.ticketMessages, (v) => tickets.has(v.ticketId));
    drop(db.blocks, (v) => v.uid === uid || v.other === uid);
    drop(db.messageReports, (v) => v.reporterId === uid);
    for (const [id, t] of db.threads) {
      if (t.studentId === uid) db.threads.set(id, { ...t, studentName: '' });
      else if (t.landlordId === uid) db.threads.set(id, { ...t, landlordName: '' });
    }
    drop(db.refresh, (v) => v.userId === uid);
    this.billings?.delete(uid);
    for (const order of this.orders?.values() ?? []) {
      if (order.landlordId === uid) {
        order.receiptPath = '';
        order.receiptDeleteAt = 0;
      }
    }
    db.admins.delete(uid);
    db.users.delete(uid);
  }
}

export class PgEraser implements Eraser {
  constructor(private readonly pool: Pool) {}

  async erase(uid: string) {
    const c = await this.pool.connect();
    const q = (sql: string, args: unknown[] = [uid]) => c.query(sql, args);
    try {
      await q('begin', []);
      for (const b of (await q(`select property_id from bookings where student_id = $1 and data->>'bedTaken' = 'true' and status = 'Accepted'`)).rows) {
        await q(`update listings set data = jsonb_set(data, '{availableBeds}', to_jsonb(coalesce((data->>'availableBeds')::int, 0) + 1)) where id = $1`, [b.property_id]);
      }
      await q('delete from bookings where student_id = $1');
      await q(`update bookings set status = 'Cancelled', data = data || '{"updatedBy":"system"}'::jsonb where landlord_id = $1 and status in ('Pending','Accepted')`);
      for (const r of (await q('delete from reviews where user_id = $1 returning property_id, data')).rows) {
        const l = (await q('select data from listings where id = $1 for update', [r.property_id])).rows[0];
        if (l) await q('update listings set data = data || $2::jsonb where id = $1', [r.property_id, JSON.stringify(rated(l.data, Number(r.data.rating) || 0))]);
      }
      const owned = 'select id from listings where landlord_id = $1';
      await q(`delete from listing_daily_stats where listing_id in (${owned})`);
      await q(`delete from listing_views where user_id = $1 or property_id in (${owned})`);
      await q(`delete from stays where id like '%\\_\\_' || $1 or data->>'propertyId' in (${owned})`);
      await q(`delete from favourites where user_id = $1 or property_id in (${owned})`);
      await q('delete from listings where landlord_id = $1');
      await q('delete from ticket_messages where ticket_id in (select id from tickets where user_id = $1)');
      await q('delete from tickets where user_id = $1');
      await q('delete from blocks where user_id = $1 or other_id = $1');
      // The plan goes; orders and payments stay (books).
      await q('delete from landlord_billing where landlord_id = $1');
      await q(`update orders set data = data || '{"receiptPath":"","receiptDeleteAt":0}'::jsonb where landlord_id = $1`);
      await q(`delete from message_reports where data->>'reporterId' = $1`);
      await q(`update threads set data = data || '{"studentName":""}'::jsonb where student_id = $1`);
      await q(`update threads set data = data || '{"landlordName":""}'::jsonb where landlord_id = $1`);
      await q('delete from refresh_tokens where user_id = $1');
      await q('delete from admins where user_id = $1');
      await q('delete from users where id = $1');
      await q('commit', []);
    } catch (e) {
      await c.query('rollback').catch(() => undefined);
      throw e;
    } finally {
      c.release();
    }
  }
}
