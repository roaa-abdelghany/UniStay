import { randomUUID } from 'node:crypto';
import { Pool, PoolClient } from 'pg';
import { Doc } from '../billing/store';
import { ChatStore, ChatTx } from './store';

const without = (d: Doc, ...keys: string[]) => Object.fromEntries(Object.entries(d).filter(([k]) => !keys.includes(k)));
const th = (r: any): Doc => ({ id: r.id, studentId: r.student_id, landlordId: r.landlord_id, propertyId: r.property_id, ...r.data });
const msg = (r: any): Doc => ({ id: r.id, threadId: r.thread_id, senderId: r.sender_id, receiverId: r.receiver_id, createdAt: Number(r.created_at), read: r.read, ...r.data });
const tk = (r: any): Doc => ({ id: r.id, userId: r.user_id, status: r.status, updatedAt: Number(r.updated_at), ...r.data });
const tm = (r: any): Doc => ({ id: r.id, ticketId: r.ticket_id, createdAt: Number(r.created_at), ...r.data });

class PgTx implements ChatTx {
  constructor(private readonly c: PoolClient) {}
  private q = (sql: string, args: unknown[] = []) => this.c.query(sql, args);

  async thread(id: string) { const r = await this.q('select * from threads where id = $1', [id]); return r.rows[0] ? th(r.rows[0]) : null; }
  async putThread(id: string, d: Doc) {
    await this.q(
      `insert into threads (id, student_id, landlord_id, property_id, last_at, data) values ($1,$2,$3,$4,$5,$6::jsonb)
       on conflict (id) do update set last_at = excluded.last_at, data = excluded.data`,
      [id, d.studentId, d.landlordId, d.propertyId, d.lastAt ?? 0, JSON.stringify(without(d, 'id', 'studentId', 'landlordId', 'propertyId'))]);
  }
  async insertMessage(d: Doc) {
    const id = randomUUID();
    await this.q('insert into messages (id, thread_id, sender_id, receiver_id, created_at, read, data) values ($1,$2,$3,$4,$5,$6,$7::jsonb)',
      [id, d.threadId, d.senderId, d.receiverId, d.createdAt, d.read === true, JSON.stringify(without(d, 'id', 'threadId', 'senderId', 'receiverId', 'createdAt', 'read'))]);
    return id;
  }
  async markRead(threadId: string, readerId: string) {
    return (await this.q('update messages set read = true where thread_id = $1 and receiver_id = $2 and read = false', [threadId, readerId])).rowCount ?? 0;
  }
  async ticket(id: string) { const r = await this.q('select * from tickets where id = $1', [id]); return r.rows[0] ? tk(r.rows[0]) : null; }
  async insertTicket(d: Doc) {
    const id = randomUUID();
    await this.q('insert into tickets (id, user_id, status, updated_at, data) values ($1,$2,$3,$4,$5::jsonb)',
      [id, d.userId, d.status, d.updatedAt, JSON.stringify(without(d, 'id', 'userId', 'status', 'updatedAt'))]);
    return id;
  }
  async patchTicket(id: string, p: Doc) {
    const { status, updatedAt, ...rest } = without(p, 'id', 'userId') as Doc;
    await this.q('update tickets set data = data || $2::jsonb, status = coalesce($3, status), updated_at = coalesce($4, updated_at) where id = $1',
      [id, JSON.stringify(rest), status ?? null, updatedAt ?? null]);
  }
  async insertTicketMessage(d: Doc) {
    const id = randomUUID();
    await this.q('insert into ticket_messages (id, ticket_id, created_at, data) values ($1,$2,$3,$4::jsonb)',
      [id, d.ticketId, d.createdAt, JSON.stringify(without(d, 'id', 'ticketId', 'createdAt'))]);
    return id;
  }
}

export class PgChatStore implements ChatStore {
  constructor(private readonly pool: Pool) {}

  async tx<T>(lockKey: string, fn: (tx: ChatTx) => Promise<T>): Promise<T> {
    const c = await this.pool.connect();
    try {
      await c.query('begin');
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

  private rows = async (sql: string, args: unknown[]) => (await this.pool.query(sql, args)).rows;

  async thread(id: string) { const r = await this.rows('select * from threads where id = $1', [id]); return r[0] ? th(r[0]) : null; }
  async threadsOf(uid: string, limit: number) {
    return (await this.rows('select * from threads where student_id = $1 or landlord_id = $1 order by last_at desc limit $2', [uid, limit])).map(th);
  }
  async messagesOf(threadId: string, limit: number, after = 0) {
    const r = await this.rows(
      `select * from (select * from messages where thread_id = $1 and created_at > $3 order by created_at desc, id desc limit $2) m order by created_at, id`, [threadId, limit, after]);
    return r.map(msg);
  }
  async message(id: string) { const r = await this.rows('select * from messages where id = $1', [id]); return r[0] ? msg(r[0]) : null; }
  async removeMessage(id: string) { return (await this.pool.query('delete from messages where id = $1', [id])).rowCount === 1; }
  async sentSince(senderId: string, since: number) {
    return Number((await this.rows('select count(*) as n from messages where sender_id = $1 and created_at > $2', [senderId, since]))[0].n);
  }

  async ticket(id: string) { const r = await this.rows('select * from tickets where id = $1', [id]); return r[0] ? tk(r[0]) : null; }
  async ticketsOf(uid: string, limit: number) { return (await this.rows('select * from tickets where user_id = $1 order by updated_at desc limit $2', [uid, limit])).map(tk); }
  async allTickets(status: string | undefined, limit: number) {
    return (await this.rows('select * from tickets where ($1::text is null or status = $1) order by updated_at desc limit $2', [status ?? null, limit])).map(tk);
  }
  async ticketMessages(ticketId: string, limit: number) {
    return (await this.rows('select * from ticket_messages where ticket_id = $1 order by created_at, id limit $2', [ticketId, limit])).map(tm);
  }

  async addReport(id: string, d: Doc) {
    const { status, createdAt, ...rest } = d;
    return (await this.pool.query('insert into message_reports (id, status, created_at, data) values ($1,$2,$3,$4::jsonb) on conflict do nothing',
      [id, status, createdAt, JSON.stringify(rest)])).rowCount === 1;
  }
  async reports(statuses: string[], limit: number) {
    return (await this.rows('select * from message_reports where status = any($1) order by created_at desc limit $2', [statuses, limit]))
      .map((r) => ({ id: r.id, status: r.status, createdAt: Number(r.created_at), ...r.data }));
  }
  async setReportStatus(id: string, status: string) {
    return (await this.pool.query('update message_reports set status = $2 where id = $1', [id, status])).rowCount === 1;
  }

  async addBlock(uid: string, other: string, name: string, at: number) {
    await this.pool.query('insert into blocks (user_id, other_id, name, at) values ($1,$2,$3,$4) on conflict (user_id, other_id) do update set name = excluded.name, at = excluded.at', [uid, other, name, at]);
  }
  async removeBlock(uid: string, other: string) { return (await this.pool.query('delete from blocks where user_id = $1 and other_id = $2', [uid, other])).rowCount === 1; }
  async blocksOf(uid: string) {
    return (await this.rows('select * from blocks where user_id = $1 order by at desc', [uid])).map((r) => ({ uid: r.user_id, other: r.other_id, name: r.name, at: Number(r.at) }));
  }
  async blockedBetween(a: string, b: string) {
    return (await this.rows('select 1 from blocks where (user_id = $1 and other_id = $2) or (user_id = $2 and other_id = $1) limit 1', [a, b])).length > 0;
  }
}
