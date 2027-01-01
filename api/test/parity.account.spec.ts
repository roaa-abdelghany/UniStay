import { Pool } from 'pg';
import { AccountService } from '../src/account/account.service';
import { Eraser, MemoryEraser, PgEraser } from '../src/account/eraser';
import { PgBillingStore } from '../src/billing/pg.store';
import { HttpsError } from '../src/common/errors';
import { PgListingStore } from '../src/listings/pg.listings';
import { PrivateFilesService } from '../src/storage/private-files.service';
import { cairoDay } from '../src/market/rules';
import { makeWorld } from './harness';

type World = Awaited<ReturnType<typeof makeWorld>>;
let w: World;
let pid: string;
let account: AccountService;
const code = (p: Promise<unknown>) => p.then(() => 'ok', (e: HttpsError) => e.code);
const place = { title: 'Sunny room', address: '12 Tahrir St', area: 'Dokki', university: 'Cairo University, Giza', monthlyRent: 3000, type: 'Private Room', gender: 'Any', lat: 30.02, lng: 31.21 };
const move = () => ({ propertyId: pid, kind: 'booking', date: '2026-12-25', timeSlot: 'Move-in' });

beforeEach(async () => {
  w = await makeWorld({ withGateway: false });
  w.db.listings.clear();
  pid = (await w.listings.create('owner', place)).id;
  account = new AccountService(
    w.identity, w.listingStore, new MemoryEraser(w.db), () => w.clock.now,
    new PrivateFilesService(w.objectStorage, w.privateFiles, w.verification, w.service, () => w.clock.now),
  );
});

describe('search around a point and by area', () => {
  it('keeps what is within the distance, nearest first; a listing without a position is left out', async () => {
    const far = (await w.listings.create('owner', { ...place, title: 'Far', area: 'Maadi', lat: 29.96, lng: 31.25 })).id;
    const blank = (await w.listings.create('owner', { ...place, title: 'No position', lat: undefined, lng: undefined })).id;
    // Over the free plan's allowance they would be paused.
    for (const id of [far, blank]) await w.listingStore.update(id, { paused: false });
    const near = { lat: 30.02, lng: 31.21 };
    expect((await w.listings.search({ near, maxKm: 2 })).items.map((l) => l.id)).toEqual([pid]);
    expect((await w.listings.search({ near, sort: 'distance' })).items.map((l) => l.id)).toEqual([pid, far]);
    expect((await w.listings.search({ area: 'Maadi' })).items.map((l) => l.id)).toEqual([far]);
  });
});

describe('daily numbers and moderation', () => {
  it('counts views, saves, requests and accepts, for the owner only', async () => {
    await w.listings.view('student', pid);
    await w.listings.view('student', pid);
    await w.market.favourite('student', pid);
    await w.market.favourite('student', pid);
    const { id } = await w.market.request('student', move());
    await w.market.change('owner', id, { status: 'Accepted' });
    const day = cairoDay(w.clock.now);
    expect(await w.listings.stats('owner', pid, day)).toEqual([expect.objectContaining({ day, views: 1, saves: 1, requests: 1, accepted: 1 })]);
    expect(await code(w.listings.stats('student', pid, 0))).toBe('permission-denied');
  });

  it('only administrators list everything and feature', async () => {
    expect(await code(w.listings.all('owner', 0, 20))).toBe('permission-denied');
    expect(await code(w.listings.setFeatured('owner', pid, true))).toBe('permission-denied');
    const second = (await w.listings.create('owner', place)).id;
    await w.listings.setFeatured('admin', pid, true);
    const page = await w.listings.all('admin', 0, 1);
    expect(page.total).toBe(2);
    expect(page.items[0].id).toBe(pid);
    expect((await w.listings.all('admin', 1, 1)).items[0].id).toBe(second);
  });
});

describe('reports about reviews and requests', () => {
  it('a request is reported by one of its two people, once, and listed apart from messages', async () => {
    const { id } = await w.market.request('student', move());
    expect(await code(w.chat.reportBooking('student2', id, { reason: 'spam' }))).toBe('not-found');
    await w.chat.reportBooking('owner', id, { reason: 'spam' });
    expect(await code(w.chat.reportBooking('owner', id, { reason: 'spam' }))).toBe('already-exists');
    expect(await w.chat.reports('admin', false, 100, 'booking')).toEqual([expect.objectContaining({ bookingId: id, studentId: 'student', reporterId: 'owner' })]);
    expect(await w.chat.reports('admin', false)).toEqual([]);
  });

  it('a review is reported by anyone but its author', async () => {
    w.db.reviews.set(`${pid}__student`, { propertyId: pid, userId: 'student', rating: 1, comment: 'bad', createdAt: 1 });
    expect(await code(w.chat.reportReview('student', `${pid}__student`, { reason: 'x' }))).toBe('not-found');
    await w.chat.reportReview('owner', `${pid}__student`, { reason: 'false' });
    expect((await w.chat.reports('admin', false, 100, 'review'))[0]).toMatchObject({ authorId: 'student', text: 'bad' });
  });
});

describe('accounts', () => {
  it('creates someone who signed up with Firebase, then updates without changing the role', async () => {
    expect(await code(w.chat.threads('newcomer'))).toBe('unauthenticated');
    await account.put('newcomer', 'new@x.test', { name: 'New Person', role: 'student' });
    expect(await code(w.chat.threads('newcomer'))).toBe('ok');
    await account.put('newcomer', 'new@x.test', { name: 'Renamed', role: 'landlord', phone: '1' });
    expect(await w.identity.user('newcomer')).toMatchObject({ name: 'Renamed', role: 'student', phone: '1' });
    expect(await code(account.put('x', 'x@x.test', { name: 'X', role: 'admin' }))).toBe('invalid-argument');
    expect(await code(account.put(undefined, '', { name: 'X', role: 'student' }))).toBe('unauthenticated');
  });

  it('a landlord\'s new name shows on their listings', async () => {
    await account.put('owner', '', { name: 'New Name' });
    expect(await w.listingStore.get(pid)).toMatchObject({ landlordName: 'New Name' });
  });

  it('deleting a student gives the bed back, recounts the rating and keeps the other side\'s messages', async () => {
    await w.listingStore.update(pid, { availableBeds: 1, rating: 3, reviewCount: 2 });
    const { id } = await w.market.request('student', move());
    await w.market.change('owner', id, { status: 'Accepted' });
    w.db.reviews.set(`${pid}__student`, { propertyId: pid, userId: 'student', rating: 1, comment: 'bad', createdAt: 1 });
    await w.market.favourite('student', pid);
    const { threadId } = await w.chat.send('student', { propertyId: pid, text: 'hello' });
    await account.erase('student');
    expect(await w.identity.user('student')).toBeNull();
    expect(await w.listingStore.get(pid)).toMatchObject({ availableBeds: 1, reviewCount: 1, rating: 5 });
    expect(await w.marketStore.booking(id)).toBeNull();
    expect(w.db.favourites.size).toBe(0);
    expect((await w.chat.messages('owner', threadId)).map((m) => m.text)).toEqual(['hello']);
    expect((await w.chat.threads('owner'))[0].withName).toBe('');
  });

  it('an old Firebase sign-in cannot delete the account', async () => {
    expect(await code(account.erase('student', w.clock.now - 11 * 60_000))).toBe('failed-precondition');
    expect(await code(account.erase('student', w.clock.now - 60_000))).toBe('ok');
  });

  it('deleting a landlord removes the listings and ends the requests on them', async () => {
    const { id } = await w.market.request('student', move());
    await account.erase('owner');
    expect(await w.listingStore.get(pid)).toBeNull();
    expect(await w.marketStore.booking(id)).toMatchObject({ status: 'Cancelled' });
  });
});

// The PostgreSQL side of the same, on a throwaway schema. Runs only with TEST_DATABASE_URL (CI sets it).
const url = process.env.TEST_DATABASE_URL;
(url ? describe : describe.skip)('erasing and counting in PostgreSQL', () => {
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

  it('counts a day, pages everything and erases a person', async () => {
    const listings = new PgListingStore(base.pool);
    await listings.put('p1', { landlordId: 'o', title: 'A', rating: 3, reviewCount: 2, availableBeds: 0, createdAt: 1 });
    await listings.bumpStat('p1', 20260101, 'views');
    await listings.bumpStat('p1', 20260101, 'views');
    expect(await listings.dailyStats('p1', 20260101, 10)).toEqual([{ day: 20260101, views: 2, saves: 0, requests: 0, accepted: 0 }]);
    expect((await listings.page(0, 10)).total).toBe(1);
    await base.pool.query(`insert into bookings (id, student_id, landlord_id, property_id, status, data) values ('b','s','o','p1','Accepted','{"bedTaken":true}')`);
    await base.pool.query(`insert into reviews (id, property_id, user_id, data) values ('p1__s','p1','s','{"rating":1}')`);
    await base.pool.query(`insert into stays (id, data) values ('p1__s','{"propertyId":"p1"}')`);
    const eraser: Eraser = new PgEraser(base.pool);
    await eraser.erase('s');
    expect(await listings.get('p1')).toMatchObject({ availableBeds: 1, reviewCount: 1, rating: 5 });
    expect((await base.pool.query('select count(*)::int as n from stays')).rows[0].n).toBe(0);
    await eraser.erase('o');
    expect(await listings.get('p1')).toBeNull();
  });
});
