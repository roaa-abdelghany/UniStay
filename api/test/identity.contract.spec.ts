// Accounts and listings storage, the same checks on every adapter (PostgreSQL only with TEST_DATABASE_URL, as in
// store.contract.spec.ts).
import { Pool } from 'pg';
import { PgBillingStore } from '../src/billing/pg.store';
import { MemoryDb } from '../src/common/memory.db';
import { MemoryIdentityStore } from '../src/identity/memory.identity';
import { PgIdentityStore } from '../src/identity/pg.identity';
import { IdentityStore } from '../src/identity/store';
import { MemoryListingStore } from '../src/listings/memory.listings';
import { PgListingStore } from '../src/listings/pg.listings';
import { ListingStore } from '../src/listings/store';
import { MemoryChatStore } from '../src/chat/memory.chat';
import { PgChatStore } from '../src/chat/pg.chat';
import { ChatStore } from '../src/chat/store';
import { MemoryMarketStore } from '../src/market/memory.market';
import { PgMarketStore } from '../src/market/pg.market';
import { MarketStore } from '../src/market/store';

const url = process.env.TEST_DATABASE_URL;
interface Kit { identity: IdentityStore; listings: ListingStore; market: MarketStore; chat: ChatStore; makeAdmin: (id: string) => Promise<void>; done: () => Promise<void> }

const memory = async (): Promise<Kit> => {
  const db = new MemoryDb();
  return { identity: new MemoryIdentityStore(db), listings: new MemoryListingStore(db), market: new MemoryMarketStore(db), chat: new MemoryChatStore(db), makeAdmin: async (id) => void db.admins.add(id), done: async () => undefined };
};

const postgres = async (): Promise<Kit> => {
  const schema = `t_${Math.random().toString(36).slice(2, 10)}`;
  const admin = new Pool({ connectionString: url });
  await admin.query(`create schema ${schema}`);
  const store = await PgBillingStore.connect(`${url}${url!.includes('?') ? '&' : '?'}options=-c%20search_path%3D${schema}`);
  return {
    identity: new PgIdentityStore(store.pool), listings: new PgListingStore(store.pool), market: new PgMarketStore(store.pool), chat: new PgChatStore(store.pool),
    makeAdmin: async (id) => void (await admin.query(`insert into ${schema}.admins (user_id) values ($1)`, [id])),
    done: async () => { await store.close(); await admin.query(`drop schema ${schema} cascade`); await admin.end(); },
  };
};

const kits: [string, () => Promise<Kit>][] = [['memory', memory], ...(url ? ([['postgres', postgres]] as [string, () => Promise<Kit>][]) : [])];

describe.each(kits)('accounts and listings storage: %s', (_n, make) => {
  let k: Kit;
  beforeEach(async () => { k = await make(); });
  afterEach(async () => k.done());

  const user = (id: string, email: string) => ({ id, role: 'student', name: 'N', email, phone: '', suspended: false, passwordHash: 'scrypt$1$1$1$a$b', createdAt: 5 });

  it('accounts: one per email, found by id and by email, admins apart', async () => {
    expect(await k.identity.createUser(user('u1', 'a@example.test'))).toBe(true);
    expect(await k.identity.createUser(user('u2', 'a@example.test'))).toBe(false);
    expect(await k.identity.createUser(user('u1', 'b@example.test'))).toBe(false);
    expect(await k.identity.user('u1')).toMatchObject({ id: 'u1', email: 'a@example.test', passwordHash: 'scrypt$1$1$1$a$b', suspended: false });
    expect((await k.identity.userByEmail('a@example.test'))!.id).toBe('u1');
    expect(await k.identity.userByEmail('none@example.test')).toBeNull();
    expect(await k.identity.isAdmin('u1')).toBe(false);
    await k.makeAdmin('u1');
    expect(await k.identity.isAdmin('u1')).toBe(true);
  });

  it('two sign-ups on the same email at the same moment: one wins', async () => {
    const r = await Promise.all([k.identity.createUser(user('x1', 'same@example.test')), k.identity.createUser(user('x2', 'same@example.test'))]);
    expect(r.filter(Boolean).length).toBe(1);
  });

  it('refresh tokens: found by hash, spent once on rotation, a family revoked together', async () => {
    const t = (id: string, hash: string) => ({ id, userId: 'u1', family: 'f1', hash, expiresAt: 99, revoked: false });
    await k.identity.saveRefresh(t('r1', 'h1'));
    expect(await k.identity.refreshByHash('h1')).toMatchObject({ id: 'r1', userId: 'u1', family: 'f1', revoked: false, expiresAt: 99 });
    expect(await k.identity.refreshByHash('nope')).toBeNull();
    const both = await Promise.all([k.identity.rotateRefresh('r1', t('r2', 'h2')), k.identity.rotateRefresh('r1', t('r3', 'h3'))]);
    expect(both.filter(Boolean).length).toBe(1);
    expect((await k.identity.refreshByHash('h1'))!.revoked).toBe(true);
    const winner = both[0] ? 'h2' : 'h3';
    expect((await k.identity.refreshByHash(winner))!.revoked).toBe(false);
    await k.identity.revokeFamily('f1');
    expect((await k.identity.refreshByHash(winner))!.revoked).toBe(true);
  });

  it('listings: create, read, merge an edit, list by owner, live only, remove', async () => {
    const a = await k.listings.create({ landlordId: 'l1', title: 'A', monthlyRent: 1, createdAt: 10 });
    const b = await k.listings.create({ landlordId: 'l1', title: 'B', monthlyRent: 2, createdAt: 20, hidden: true });
    const c = await k.listings.create({ landlordId: 'l2', title: 'C', monthlyRent: 3, createdAt: 30, paused: true });
    const d = await k.listings.create({ landlordId: 'l2', title: 'D', monthlyRent: 4, createdAt: 40 });
    expect(await k.listings.get(a)).toMatchObject({ id: a, landlordId: 'l1', title: 'A' });
    expect(await k.listings.get('missing')).toBeNull();
    expect(await k.listings.update(a, { monthlyRent: 9, landlordId: 'l9' })).toBe(true);
    expect(await k.listings.get(a)).toMatchObject({ monthlyRent: 9, landlordId: 'l1', title: 'A' });
    expect(await k.listings.update('missing', { x: 1 })).toBe(false);
    expect((await k.listings.byLandlord('l1')).map((l) => l.id).sort()).toEqual([a, b].sort());
    expect((await k.listings.live(10)).map((l) => l.id)).toEqual([d, a]);
    expect((await k.listings.live(1)).map((l) => l.id)).toEqual([d]);
    expect(await k.listings.remove(a)).toBe(true);
    expect(await k.listings.remove(a)).toBe(false);
    void c;
  });

  it('requests: a unit of work is all or nothing, finds a student\'s open ones and the accepted slot', async () => {
    const l = await k.listings.create({ landlordId: 'l1', title: 'A', monthlyRent: 1, createdAt: 1 });
    const mk = (student: string, date: string, status = 'Pending') => ({ studentId: student, landlordId: 'l1', propertyId: l, status, kind: 'visit', date, timeSlot: '10:00 AM', createdAt: Date.now() });
    const a = await k.market.tx('t', (t) => t.insertBooking(mk('s1', '2026-12-25')));
    await expect(k.market.tx('t', async (t) => { await t.insertBooking(mk('s1', '2026-12-26')); throw new Error('boom'); })).rejects.toThrow('boom');
    expect((await k.market.bookingsOf('s1', 10)).length).toBe(1);
    expect(await k.market.booking(a)).toMatchObject({ id: a, studentId: 's1', landlordId: 'l1', propertyId: l, status: 'Pending', date: '2026-12-25' });
    await k.market.tx('t', (t) => t.patchBooking(a, { status: 'Accepted', updatedBy: 'l1' }));
    expect(await k.market.booking(a)).toMatchObject({ status: 'Accepted', updatedBy: 'l1', date: '2026-12-25' });
    await k.market.tx('t', async (t) => {
      expect((await t.activeBookingsOf('s1')).length).toBe(1);
      expect((await t.acceptedAt(l, '2026-12-25', '10:00 AM', 'none')).length).toBe(1);
      expect((await t.acceptedAt(l, '2026-12-25', '10:00 AM', a)).length).toBe(0);
      expect((await t.acceptedAt(l, '2026-12-25', '11:00 AM', 'none')).length).toBe(0);
    });
    expect((await k.market.bookingsOf('l1', 10)).length).toBe(1);
    expect(await k.market.booking('missing')).toBeNull();
  });

  it('deletes a booking inside its unit of work', async () => {
    const id = await k.market.tx('booking', (tx) => tx.insertBooking({
      studentId: 's1', landlordId: 'l1', propertyId: 'p1', status: 'Pending', createdAt: 1,
    }));
    await k.market.tx(`booking:${id}`, (tx) => tx.deleteBooking(id));
    expect(await k.market.booking(id)).toBeNull();
  });

  it('stays, reviews and favourites', async () => {
    const l = await k.listings.create({ landlordId: 'l1', title: 'A', monthlyRent: 1, createdAt: 1, rating: 0, reviewCount: 0 });
    await k.market.tx('t', async (t) => {
      await t.putStay(`${l}__s1`, { studentId: 's1', fromDay: 20261225 });
      await t.putReview(`${l}__s1`, { propertyId: l, userId: 's1', rating: 5, createdAt: 2 });
      await t.putReview(`${l}__s2`, { propertyId: l, userId: 's2', rating: 3, createdAt: 3 });
      await t.patchListing(l, { rating: 4, reviewCount: 2 });
    });
    await k.market.tx('t', async (t) => {
      expect(await t.stay(`${l}__s1`)).toMatchObject({ fromDay: 20261225 });
      expect(await t.review(`${l}__s2`)).toMatchObject({ rating: 3, userId: 's2' });
      expect(await t.listing(l)).toMatchObject({ rating: 4, reviewCount: 2, title: 'A' });
      await t.deleteStay(`${l}__s1`);
      await t.deleteReview(`${l}__s2`);
    });
    expect((await k.market.reviewsOf(l, 10)).map((r) => r.userId)).toEqual(['s1']);
    await k.market.tx('t', async (t) => expect(await t.stay(`${l}__s1`)).toBeNull());
    expect(await k.market.addFavourite('s1', l, 10)).toBe(true);
    expect(await k.market.addFavourite('s1', l, 11)).toBe(false);
    expect(await k.market.addFavourite('s1', 'other', 12)).toBe(true);
    expect(await k.market.favouritesOf('s1', 10)).toEqual(['other', l]);
    expect(await k.market.removeFavourite('s1', l)).toBe(true);
    expect(await k.market.removeFavourite('s1', l)).toBe(false);
    expect(await k.market.favouritesOf('s2', 10)).toEqual([]);
  });

  it('chat: threads, messages, reading, counts, all-or-nothing', async () => {
    await k.chat.tx('t', async (t) => {
      await t.putThread('p__s', { propertyId: 'p', studentId: 's', landlordId: 'l', propertyTitle: 'P', lastAt: 5, unreadLandlord: 1, unreadStudent: 0 });
      await t.insertMessage({ threadId: 'p__s', senderId: 's', receiverId: 'l', text: 'one', createdAt: 5, read: false });
      await t.insertMessage({ threadId: 'p__s', senderId: 's', receiverId: 'l', text: 'two', createdAt: 6, read: false });
    });
    await expect(k.chat.tx('t', async (t) => { await t.insertMessage({ threadId: 'p__s', senderId: 's', receiverId: 'l', text: 'lost', createdAt: 7, read: false }); throw new Error('boom'); })).rejects.toThrow('boom');
    expect(await k.chat.thread('p__s')).toMatchObject({ studentId: 's', landlordId: 'l', propertyTitle: 'P', unreadLandlord: 1 });
    expect((await k.chat.threadsOf('l', 10)).map((x) => x.id)).toEqual(['p__s']);
    expect((await k.chat.messagesOf('p__s', 10)).map((m) => m.text)).toEqual(['one', 'two']);
    expect((await k.chat.messagesOf('p__s', 1)).map((m) => m.text)).toEqual(['two']);
    expect((await k.chat.messagesOf('p__s', 10, 5)).map((m) => m.text)).toEqual(['two']);
    expect(await k.chat.sentSince('s', 5)).toBe(1);
    expect(await k.chat.sentSince('s', 0)).toBe(2);
    expect(await k.chat.tx('t', (t) => t.markRead('p__s', 'l'))).toBe(2);
    expect(await k.chat.tx('t', (t) => t.markRead('p__s', 'l'))).toBe(0);
    const [m] = await k.chat.messagesOf('p__s', 1);
    expect(m.read).toBe(true);
    expect(await k.chat.removeMessage(m.id)).toBe(true);
    expect(await k.chat.message(m.id)).toBeNull();
  });

  it('support tickets and blocks', async () => {
    const id = await k.chat.tx('t', async (t) => {
      const tid = await t.insertTicket({ userId: 'u', status: 'open', updatedAt: 5, subject: 'S', createdAt: 5 });
      await t.insertTicketMessage({ ticketId: tid, senderId: 'u', text: 'hi', createdAt: 5 });
      return tid;
    });
    await k.chat.tx('t', async (t) => {
      await t.patchTicket(id, { status: 'answered', updatedAt: 9, unread: true });
      await t.insertTicketMessage({ ticketId: id, senderId: 'a', fromSupport: true, text: 'yo', createdAt: 9 });
    });
    expect(await k.chat.ticket(id)).toMatchObject({ id, userId: 'u', status: 'answered', updatedAt: 9, subject: 'S', unread: true });
    expect((await k.chat.ticketsOf('u', 10)).length).toBe(1);
    expect((await k.chat.allTickets('answered', 10)).length).toBe(1);
    expect((await k.chat.allTickets('open', 10)).length).toBe(0);
    expect((await k.chat.allTickets(undefined, 10)).length).toBe(1);
    expect((await k.chat.ticketMessages(id, 10)).map((m) => m.text)).toEqual(['hi', 'yo']);
    await k.chat.addBlock('a', 'b', 'Bee', 1);
    await k.chat.addBlock('a', 'b', 'Bee2', 2);
    expect(await k.chat.blocksOf('a')).toEqual([{ uid: 'a', other: 'b', name: 'Bee2', at: 2 }]);
    expect(await k.chat.blockedBetween('b', 'a')).toBe(true);
    expect(await k.chat.blockedBetween('a', 'c')).toBe(false);
    expect(await k.chat.removeBlock('a', 'b')).toBe(true);
    expect(await k.chat.blockedBetween('b', 'a')).toBe(false);
  });

  it('copy and admin helpers: upsert users, search, suspend, counts, listings under a given id, reports', async () => {
    const u = (id: string, email: string, over: any = {}) => ({ id, role: 'student', name: `Name ${id}`, email, phone: '', suspended: false, createdAt: 5, ...over });
    expect(await k.identity.putUser(u('a', 'a@example.test'))).toBe('created');
    await k.identity.createUser({ ...u('b', 'b@example.test'), role: 'landlord', passwordHash: 'scrypt$1$1$1$a$b' });
    expect(await k.identity.putUser(u('a', 'a2@example.test', { name: 'Renamed' }))).toBe('updated');
    expect(await k.identity.putUser(u('b', 'b@example.test', { role: 'landlord', suspended: true }))).toBe('updated');
    expect((await k.identity.user('b'))!.passwordHash).toBe('scrypt$1$1$1$a$b');
    expect(await k.identity.putUser(u('c', 'a2@example.test'))).toBe('email-taken');
    expect((await k.identity.searchUsers('renamed', 10)).map((x) => x.id)).toEqual(['a']);
    expect((await k.identity.searchUsers('B@EXAMPLE', 10)).map((x) => x.id)).toEqual(['b']);
    expect((await k.identity.searchUsers('', 10)).length).toBe(2);
    expect((await k.identity.searchUsers('100%', 10)).length).toBe(0);
    expect(await k.identity.setSuspended('a', true)).toBe(true);
    expect(await k.identity.setSuspended('nobody', true)).toBe(false);
    await k.identity.addAdmin('a');
    await k.identity.addAdmin('a');
    expect(await k.identity.isAdmin('a')).toBe(true);
    expect(await k.identity.userCounts()).toEqual({ student: 1, landlord: 1, admin: 1, suspended: 2 });

    await k.listings.put('fs-1', { landlordId: 'b', title: 'Copied', monthlyRent: 5, createdAt: 3, featured: true });
    await k.listings.put('fs-1', { landlordId: 'b', title: 'Copied again', monthlyRent: 6, createdAt: 3, hidden: true });
    await k.listings.put('fs-2', { landlordId: 'b', title: 'Two', monthlyRent: 7, createdAt: 4, paused: true });
    expect(await k.listings.get('fs-1')).toMatchObject({ id: 'fs-1', landlordId: 'b', title: 'Copied again' });
    expect(await k.listings.counts()).toEqual({ total: 2, hidden: 1, paused: 1, featured: 0 });

    expect(await k.market.insertReport('p__s', { propertyId: 'p', status: 'open', createdAt: 9, reason: 'r' })).toBe(true);
    expect(await k.market.insertReport('p__s', { propertyId: 'p', status: 'open', createdAt: 9, reason: 'again' })).toBe(false);
    expect(await k.market.report('p__s')).toMatchObject({ id: 'p__s', propertyId: 'p', status: 'open', reason: 'r' });
    expect(await k.market.patchReport('p__s', { status: 'resolved', resolvedBy: 'a' })).toBe(true);
    expect(await k.market.patchReport('nope', { status: 'resolved' })).toBe(false);
    expect((await k.market.reports('open', 10)).length).toBe(0);
    expect((await k.market.reports(undefined, 10))[0]).toMatchObject({ status: 'resolved', resolvedBy: 'a' });
    expect(await k.market.bookingCounts()).toEqual({});
  });

  it('views count once per person; access follows accepted requests and stays', async () => {
    const l = await k.listings.create({ landlordId: 'l1', title: 'A', monthlyRent: 1, createdAt: 1 });
    expect(await k.listings.addView(l, 's1')).toBe(true);
    expect(await k.listings.addView(l, 's1')).toBe(false);
    expect(await k.listings.addView(l, 's2')).toBe(true);
    expect(await k.listings.addView('missing', 's1')).toBe(false);
    expect((await k.listings.get(l))!.views).toBe(2);
    expect(await k.market.hasAccess('s1', l)).toBe(false);
    const b = await k.market.tx('t', (t) => t.insertBooking({ studentId: 's1', landlordId: 'l1', propertyId: l, status: 'Pending', kind: 'visit', date: '2026-12-25', timeSlot: '10:00 AM', createdAt: 1 }));
    expect(await k.market.hasAccess('s1', l)).toBe(false);
    await k.market.tx('t', (t) => t.patchBooking(b, { status: 'Accepted' }));
    expect(await k.market.hasAccess('s1', l)).toBe(true);
    await k.market.tx('t', async (t) => { await t.putStay(`${l}__s2`, { studentId: 's2', fromDay: 20261225 }); });
    expect(await k.market.hasAccess('s2', l)).toBe(true);
    expect(await k.market.hasAccess('s3', l)).toBe(false);
  });
});
