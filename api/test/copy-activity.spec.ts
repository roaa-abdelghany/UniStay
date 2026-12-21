import { Pool } from 'pg';
import { PgBillingStore } from '../src/billing/pg.store';
import { PgChatStore } from '../src/chat/pg.chat';
import { PgMarketStore } from '../src/market/pg.market';
import { PgActivityTarget } from '../src/migrate/target';
import { ActivitySource, Rows, copyActivity } from '../src/migrate/activity';
import { MemoryActivityTarget } from '../src/migrate/target';
import { makeWorld } from './harness';

type Docs = Record<string, Record<string, any>>;
const rows = (docs: Docs = {}): Rows => (async function* () { for (const e of Object.entries(docs)) yield e; })();

const source = (over: Partial<Record<'users' | 'bookings' | 'stays' | 'reviews' | 'messages' | 'tickets', Docs>> & { blocks?: [string, string, any][] } = {}): ActivitySource => ({
  users: () => rows(over.users),
  bookings: () => rows(over.bookings),
  stays: () => rows(over.stays),
  reviews: () => rows(over.reviews),
  messages: () => rows(over.messages),
  tickets: () => rows(over.tickets),
  ticketMessages: (id) => rows(id === 't1' ? { a: { senderId: 'student', fromSupport: false, text: 'Help', createdAt: 5 } } : {}),
  async *blocks() { yield* over.blocks ?? []; },
});

const place = { title: 'Sunny room', address: '12 Tahrir St', area: 'Dokki', university: 'Cairo University, Giza', monthlyRent: 3000, type: 'Private Room', gender: 'Any' };

async function world() {
  const w = await makeWorld({ withGateway: false });
  w.db.listings.clear();
  const pid = (await w.listings.create('owner', place)).id;
  const run = (s: ActivitySource, dryRun = false) =>
    copyActivity(s, { identity: w.identity, listings: w.listingStore, activity: new MemoryActivityTarget(w.db) }, { dryRun });
  return { w, pid, run };
}

const booking = (pid: string, over: any = {}) => ({ studentId: 'student', landlordId: 'owner', propertyId: pid, kind: 'booking', date: '2026-01-10', status: 'Accepted', createdAt: 1, ...over });

describe('copying activity', () => {
  it('copies requests, stays, reviews and saved places, and they work through the API', async () => {
    const { w, pid, run } = await world();
    const report = await run(source({
      users: { student: { role: 'student', name: 'Sara Ali', favorites: [pid, 7] } },
      bookings: { b1: booking(pid), bad: { status: 'Accepted' }, odd: booking(pid, { status: 'Lost' }) },
      stays: { [`${pid}__student`]: { propertyId: pid, studentId: 'student', fromDay: 20260110 }, broken: {} },
      reviews: { [`${pid}__student`]: { propertyId: pid, userId: 'student', rating: 5, createdAt: 3 }, other: { propertyId: pid, userId: 'student' } },
    }));
    expect(report.bookings).toMatchObject({ read: 3, written: 1 });
    expect(report.stays.written).toBe(1);
    expect(report.reviews.written).toBe(1);
    expect(report.favourites.written).toBe(1);
    expect(await w.marketStore.booking('b1')).toMatchObject({ status: 'Accepted', studentId: 'student' });
    expect(w.db.stays.get(`${pid}__student`)).toMatchObject({ bookingId: 'b1' });
    expect((await w.market.favourites('student')).map((p) => p.id)).toEqual([pid]);
    expect((await w.market.mine('student')).map((b) => b.id)).toEqual(['b1']);
  });

  it('builds one conversation per listing and student, with unread counts, whoever wrote', async () => {
    const { w, pid, run } = await world();
    const msg = (from: string, to: string, at: number, read: boolean, text: string) => ({ propertyId: pid, propertyTitle: 'Sunny room', senderId: from, receiverId: to, createdAt: at, read, text });
    const report = await run(source({
      users: { student: { role: 'student', name: 'Sara Ali' }, owner: { role: 'landlord', name: 'Omar Hassan' } },
      messages: { m2: msg('owner', 'student', 20, false, 'Yes'), m1: msg('student', 'owner', 10, true, 'Free?'), bad: { senderId: 'student' } },
    }));
    expect(report.messages.written).toBe(2);
    expect(report.threads.written).toBe(1);
    expect(await w.chat.threads('student')).toEqual([expect.objectContaining({ id: `${pid}__student`, withName: 'Omar Hassan', unread: 1, lastMessage: 'Yes', lastSenderId: 'owner' })]);
    expect((await w.chat.messages('owner', `${pid}__student`)).map((m) => m.text)).toEqual(['Free?', 'Yes']);
  });

  it('copies tickets with their messages, and blocks; running again changes nothing', async () => {
    const { w, run } = await world();
    const s = source({
      tickets: { t1: { userId: 'student', subject: 'Help', status: 'open', createdAt: 5, updatedAt: 5 }, t2: { subject: 'x' } },
      blocks: [['student', 'owner', { name: 'Omar', createdAt: 9 }]],
    });
    const first = await run(s);
    expect(first.tickets).toMatchObject({ read: 2, written: 1 });
    expect(first.ticketMessages.written).toBe(1);
    await run(s);
    expect(w.db.tickets.size).toBe(1);
    expect(w.db.ticketMessages.size).toBe(1);
    expect((await w.chat.blocks('student')).map((b) => b.userId)).toEqual(['owner']);
  });

  it('a dry run writes nothing', async () => {
    const { w, pid, run } = await world();
    const report = await run(source({ bookings: { b1: booking(pid) } }), true);
    expect(report.bookings.written).toBe(1);
    expect(w.db.bookings.size).toBe(0);
  });
});

// The PostgreSQL writes and the message reports, on a throwaway schema. Runs only with TEST_DATABASE_URL (CI sets it).
const url = process.env.TEST_DATABASE_URL;
(url ? describe : describe.skip)('copying into PostgreSQL', () => {
  const schema = `t_${Math.random().toString(36).slice(2, 10)}`;
  let admin: Pool;
  let base: PgBillingStore;

  beforeAll(async () => {
    admin = new Pool({ connectionString: url });
    await admin.query(`create schema ${schema}`);
    base = await PgBillingStore.connect(`${url}${url!.includes('?') ? '&' : '?'}options=-c%20search_path%3D${schema}`);
  });
  afterAll(async () => {
    await base.close();
    await admin.query(`drop schema ${schema} cascade`);
    await admin.end();
  });

  it('writes everything, twice, and the stores read it back', async () => {
    const { w, pid } = await world();
    const market = new PgMarketStore(base.pool);
    const chat = new PgChatStore(base.pool);
    const s = source({
      users: { student: { role: 'student', name: 'Sara Ali', favorites: [pid] } },
      bookings: { b1: booking(pid) },
      stays: { [`${pid}__student`]: { propertyId: pid, studentId: 'student', fromDay: 20260110 } },
      reviews: { [`${pid}__student`]: { propertyId: pid, userId: 'student', rating: 5, createdAt: 3 } },
      messages: { m1: { propertyId: pid, senderId: 'student', receiverId: 'owner', createdAt: 10, read: false, text: 'Free?' } },
      tickets: { t1: { userId: 'student', subject: 'Help', status: 'open', createdAt: 5, updatedAt: 5 } },
      blocks: [['student', 'owner', { name: 'Omar', createdAt: 9 }]],
    });
    const to = { identity: w.identity, listings: w.listingStore, activity: new PgActivityTarget(base.pool) };
    await copyActivity(s, to);
    await copyActivity(s, to);
    expect(await market.booking('b1')).toMatchObject({ status: 'Accepted', studentId: 'student', createdAt: 1 });
    expect(await market.favouritesOf('student', 10)).toEqual([pid]);
    expect(await market.reviewsOf(pid, 10)).toHaveLength(1);
    expect(await chat.thread(`${pid}__student`)).toMatchObject({ landlordId: 'owner', unreadLandlord: 1 });
    expect((await chat.messagesOf(`${pid}__student`, 10)).map((m) => m.text)).toEqual(['Free?']);
    expect(await chat.ticketMessages('t1', 10)).toHaveLength(1);
    expect(await chat.blockedBetween('owner', 'student')).toBe(true);
  });

  it('keeps one report per person and message', async () => {
    const chat = new PgChatStore(base.pool);
    const report = { messageId: 'm1', reporterId: 'owner', senderId: 'student', text: 'x', reason: 'spam', status: 'open', createdAt: 7 };
    expect(await chat.addReport('m1__owner', report)).toBe(true);
    expect(await chat.addReport('m1__owner', report)).toBe(false);
    expect((await chat.reports(['open'], 10))[0]).toMatchObject({ messageId: 'm1', createdAt: 7 });
    expect(await chat.setReportStatus('m1__owner', 'resolved')).toBe(true);
    expect(await chat.reports(['open'], 10)).toEqual([]);
  });
});
