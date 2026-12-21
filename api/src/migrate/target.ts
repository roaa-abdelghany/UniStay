import { Pool } from 'pg';
import { Doc } from '../billing/store';
import { MemoryDb, clone } from '../common/memory.db';

/** Where copied activity goes: each write is an upsert by the old id. */
export interface ActivityTarget {
  putBooking(id: string, doc: Doc): Promise<void>;
  putStay(id: string, doc: Doc): Promise<void>;
  putReview(id: string, doc: Doc): Promise<void>;
  putFavourite(uid: string, propertyId: string, at: number): Promise<void>;
  putThread(id: string, doc: Doc): Promise<void>;
  putMessage(id: string, doc: Doc): Promise<void>;
  putTicket(id: string, doc: Doc): Promise<void>;
  putTicketMessage(id: string, doc: Doc): Promise<void>;
  putBlock(uid: string, other: string, name: string, at: number): Promise<void>;
}

export interface BillingTarget {
  putCatalog(doc: Doc): Promise<void>;
  putOrder(id: string, doc: Doc): Promise<void>;
  putBilling(landlordId: string, doc: Doc): Promise<void>;
  putPromotion(orderId: string, doc: Doc): Promise<void>;
  putPayment(id: string, doc: Doc): Promise<void>;
  /** The next receipt comes after `n` at least. */
  raiseReceiptCounter(n: number): Promise<void>;
}

export class PgBillingTarget implements BillingTarget {
  constructor(private readonly pool: Pool) {}

  private async run(sql: string, args: unknown[]) { await this.pool.query(sql, args); }

  putCatalog(d: Doc) {
    return this.run(`insert into billing_catalog (id, data) values ('config', $1::jsonb) on conflict (id) do update set data = excluded.data`, [JSON.stringify(d)]);
  }
  putOrder(id: string, d: Doc) {
    return this.run(
      `insert into orders (id, landlord_id, status, created_at, data) values ($1,$2,$3,$4,$5::jsonb)
       on conflict (id) do update set status = excluded.status, data = excluded.data`,
      [id, d.landlordId, d.status, Number(d.createdAt) || 0, JSON.stringify(d)]);
  }
  putBilling(landlordId: string, d: Doc) {
    return this.run('insert into landlord_billing (landlord_id, data) values ($1,$2::jsonb) on conflict (landlord_id) do update set data = excluded.data', [landlordId, JSON.stringify(d)]);
  }
  putPromotion(orderId: string, d: Doc) {
    return this.run('insert into promotions (order_id, data) values ($1,$2::jsonb) on conflict (order_id) do update set data = excluded.data', [orderId, JSON.stringify(d)]);
  }
  putPayment(id: string, d: Doc) {
    return this.run('insert into payments (id, order_id, received_at, data) values ($1,$2,$3,$4::jsonb) on conflict (id) do update set data = excluded.data',
      [id, d.orderId ?? null, Number(d.receivedAt) || 0, JSON.stringify(d)]);
  }
  raiseReceiptCounter(n: number) {
    return this.run(`insert into counters (name, n) values ('orders', $1) on conflict (name) do update set n = greatest(counters.n, excluded.n)`, [n]);
  }
}

export class MemoryActivityTarget implements ActivityTarget {
  constructor(private readonly db: MemoryDb) {}
  async putBooking(id: string, doc: Doc) { this.db.bookings.set(id, clone(doc)); }
  async putStay(id: string, doc: Doc) { this.db.stays.set(id, clone(doc)); }
  async putReview(id: string, doc: Doc) { this.db.reviews.set(id, clone(doc)); }
  async putFavourite(uid: string, propertyId: string, at: number) { this.db.favourites.set(`${uid}__${propertyId}`, { uid, propertyId, at }); }
  async putThread(id: string, doc: Doc) { this.db.threads.set(id, clone(doc)); }
  async putMessage(id: string, doc: Doc) { this.db.messages.set(id, clone(doc)); }
  async putTicket(id: string, doc: Doc) { this.db.tickets.set(id, clone(doc)); }
  async putTicketMessage(id: string, doc: Doc) { this.db.ticketMessages.set(id, clone(doc)); }
  async putBlock(uid: string, other: string, name: string, at: number) { this.db.blocks.set(`${uid}__${other}`, { uid, other, name, at }); }
}

const without = (d: Doc, ...keys: string[]) => JSON.stringify(Object.fromEntries(Object.entries(d).filter(([k]) => !keys.includes(k) && k !== 'id')));

export class PgActivityTarget implements ActivityTarget {
  constructor(private readonly pool: Pool) {}

  private async run(sql: string, args: unknown[]) { await this.pool.query(sql, args); }

  putBooking(id: string, d: Doc) {
    return this.run(
      `insert into bookings (id, student_id, landlord_id, property_id, status, data) values ($1,$2,$3,$4,$5,$6::jsonb)
       on conflict (id) do update set status = excluded.status, data = excluded.data`,
      [id, d.studentId, d.landlordId, d.propertyId, d.status, without(d, 'studentId', 'landlordId', 'propertyId', 'status')]);
  }
  putStay(id: string, d: Doc) {
    return this.run('insert into stays (id, data) values ($1,$2::jsonb) on conflict (id) do update set data = excluded.data', [id, without(d)]);
  }
  putReview(id: string, d: Doc) {
    return this.run('insert into reviews (id, property_id, user_id, data) values ($1,$2,$3,$4::jsonb) on conflict (id) do update set data = excluded.data',
      [id, d.propertyId, d.userId, without(d, 'propertyId', 'userId')]);
  }
  putFavourite(uid: string, propertyId: string, at: number) {
    return this.run('insert into favourites (user_id, property_id, at) values ($1,$2,$3) on conflict (user_id, property_id) do update set at = excluded.at', [uid, propertyId, at]);
  }
  putThread(id: string, d: Doc) {
    return this.run(
      `insert into threads (id, student_id, landlord_id, property_id, last_at, data) values ($1,$2,$3,$4,$5,$6::jsonb)
       on conflict (id) do update set last_at = excluded.last_at, data = excluded.data`,
      [id, d.studentId, d.landlordId, d.propertyId, d.lastAt ?? 0, without(d, 'studentId', 'landlordId', 'propertyId')]);
  }
  putMessage(id: string, d: Doc) {
    return this.run(
      `insert into messages (id, thread_id, sender_id, receiver_id, created_at, read, data) values ($1,$2,$3,$4,$5,$6,$7::jsonb)
       on conflict (id) do update set read = excluded.read, data = excluded.data`,
      [id, d.threadId, d.senderId, d.receiverId, d.createdAt, d.read === true, without(d, 'threadId', 'senderId', 'receiverId', 'createdAt', 'read')]);
  }
  putTicket(id: string, d: Doc) {
    return this.run(
      `insert into tickets (id, user_id, status, updated_at, data) values ($1,$2,$3,$4,$5::jsonb)
       on conflict (id) do update set status = excluded.status, updated_at = excluded.updated_at, data = excluded.data`,
      [id, d.userId, d.status, d.updatedAt, without(d, 'userId', 'status', 'updatedAt')]);
  }
  putTicketMessage(id: string, d: Doc) {
    return this.run('insert into ticket_messages (id, ticket_id, created_at, data) values ($1,$2,$3,$4::jsonb) on conflict (id) do update set data = excluded.data',
      [id, d.ticketId, d.createdAt, without(d, 'ticketId', 'createdAt')]);
  }
  putBlock(uid: string, other: string, name: string, at: number) {
    return this.run('insert into blocks (user_id, other_id, name, at) values ($1,$2,$3,$4) on conflict (user_id, other_id) do update set name = excluded.name, at = excluded.at', [uid, other, name, at]);
  }
}
