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
import { MemoryMarketStore } from '../src/market/memory.market';
import { PgMarketStore } from '../src/market/pg.market';
import { MarketStore } from '../src/market/store';

const url = process.env.TEST_DATABASE_URL;
interface Kit { identity: IdentityStore; listings: ListingStore; market: MarketStore; makeAdmin: (id: string) => Promise<void>; done: () => Promise<void> }

const memory = async (): Promise<Kit> => {
  const db = new MemoryDb();
  return { identity: new MemoryIdentityStore(db), listings: new MemoryListingStore(db), market: new MemoryMarketStore(db), makeAdmin: async (id) => void db.admins.add(id), done: async () => undefined };
};

const postgres = async (): Promise<Kit> => {
  const schema = `t_${Math.random().toString(36).slice(2, 10)}`;
  const admin = new Pool({ connectionString: url });
  await admin.query(`create schema ${schema}`);
  const store = await PgBillingStore.connect(`${url}${url!.includes('?') ? '&' : '?'}options=-c%20search_path%3D${schema}`);
  return {
    identity: new PgIdentityStore(store.pool), listings: new PgListingStore(store.pool), market: new PgMarketStore(store.pool),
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
});
