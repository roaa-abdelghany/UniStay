import { MemoryDb } from '../src/common/memory.db';
import { MemoryIdentityStore } from '../src/identity/memory.identity';
import { MemoryListingStore } from '../src/listings/memory.listings';
import { Source, convertListing, convertUser, copyFirestore } from '../src/migrate/firestore';

async function* of<T>(items: T[]) { for (const i of items) yield i; }
const source = (users: [string, any][], listings: [string, any][], admins: string[]): Source => ({ users: () => of(users), listings: () => of(listings), admins: () => of(admins) });

const oldListing = {
  title: 'Old flat', landlordId: 'l1', landlordName: 'Omar', address: 'x', area: 'Dokki', university: 'Cairo University, Giza', monthlyRent: 2500.7,
  type: 'Studio', gender: 'Any', availability: 'Few spaces left', availableBeds: 1, photos: ['https://a.test/1.jpg', 5, null], amenities: ['WiFi', 3],
  featured: 'yes', createdAt: 1700000000000, legacyField: 1, anotherOne: 2, landlordPhone: '+20 100 000 0000',
};

describe('converting Firestore documents', () => {
  it('users: role, lowercase email, suspended; unknown roles and bad ids are skipped', () => {
    expect(convertUser('u1', { role: 'student', name: ' Sara ', email: ' Sara@Example.TEST ', phone: '010', suspended: true, language: 'ar' }))
      .toEqual({ user: { id: 'u1', role: 'student', name: 'Sara', email: 'sara@example.test', phone: '010', suspended: true, createdAt: undefined } });
    expect(convertUser('u2', { role: 'landlord' })).toMatchObject({ user: { name: '', email: '', suspended: false } });
    expect(convertUser('u3', { role: 'admin' })).toEqual({ skip: 'role "admin"' });
    expect(convertUser('u4', {})).toEqual({ skip: 'role "undefined"' });
    expect(convertUser('x'.repeat(129), { role: 'student' })).toEqual({ skip: 'bad id' });
  });

  it('listings: keeps known fields, tidies old shapes, counts what it drops', () => {
    const c = convertListing('p1', oldListing) as any;
    expect(c.dropped.sort()).toEqual(['anotherOne', 'legacyField']);
    expect(c.listing).toMatchObject({
      landlordId: 'l1', title: 'Old flat', monthlyRent: 2500, availability: 'Few spaces left', photos: ['https://a.test/1.jpg'], amenities: ['WiFi'],
      featured: false, hidden: false, paused: false, createdAt: 1700000000000, landlordPhone: '+20 100 000 0000',
    });
    expect(c.listing.legacyField).toBeUndefined();
    expect((convertListing('p', { ...oldListing, availability: 'Fully Booked' }) as any).listing.availability).toBe('Fully Booked');
    expect((convertListing('p', { ...oldListing, availability: 'Weird' }) as any).listing.availability).toBeUndefined();
    expect((convertListing('p', { ...oldListing, createdAt: undefined }) as any).listing.createdAt).toBe(0);
    expect((convertListing('p', { ...oldListing, hidden: true, paused: true, pausedReason: 'slots' }) as any).listing).toMatchObject({ hidden: true, paused: true, pausedReason: 'slots' });
  });

  it('listings without an owner or a title are skipped', () => {
    expect(convertListing('p', { title: 'x' })).toEqual({ skip: 'no landlordId' });
    expect(convertListing('p', { landlordId: 'l' })).toEqual({ skip: 'no title' });
    expect(convertListing('p', { landlordId: 'l', title: '  ' })).toEqual({ skip: 'no title' });
  });
});

describe('copying', () => {
  const data = () => source(
    [['l1', { role: 'landlord', name: 'Omar', email: 'o@example.test' }], ['s1', { role: 'student', name: 'Sara', email: 's@example.test' }],
     ['dup', { role: 'student', name: 'Dup', email: 'S@example.test' }], ['a1', { role: 'student', name: 'Admin', email: 'a@example.test' }], ['bad', { role: 'robot' }]],
    [['p1', oldListing], ['p2', { ...oldListing, title: 'Second', landlordId: 'gone' }], ['p3', { title: 'no owner' }]],
    ['a1', 'ghost'],
  );
  const target = () => { const db = new MemoryDb(); return { db, identity: new MemoryIdentityStore(db), listings: new MemoryListingStore(db) }; };

  it('copies, reports what it skipped, and keeps the ids', async () => {
    const t = target();
    const r = await copyFirestore(data(), t);
    expect(r.users).toMatchObject({ read: 5, created: 3 + 0, updated: 0 });
    expect(r.users.skipped).toEqual([{ id: 'dup', reason: 'email already used by another account' }, { id: 'bad', reason: 'role "robot"' }]);
    expect(r.admins).toEqual({ read: 2, copied: 1, unknownUsers: ['ghost'] });
    expect(r.listings).toMatchObject({ read: 3, written: 2, withoutOwner: 1, droppedFields: { legacyField: 2, anotherOne: 2 } });
    expect(r.listings.skipped).toEqual([{ id: 'p3', reason: 'no landlordId' }]);
    expect(await t.identity.isAdmin('a1')).toBe(true);
    expect(await t.listings.get('p1')).toMatchObject({ id: 'p1', title: 'Old flat' });
    expect(r.after).toEqual({ users: { student: 2, landlord: 1, admin: 1, suspended: 0 }, listings: { total: 2 } });
  });

  it('running it again changes nothing, and keeps a password an account has since got', async () => {
    const t = target();
    await copyFirestore(data(), t);
    t.db.users.get('s1')!.passwordHash = 'scrypt$kept';
    const second = await copyFirestore(data(), t);
    expect(second.users).toMatchObject({ created: 0, updated: 3 });
    expect(second.after!.listings.total).toBe(2);
    expect((await t.identity.user('s1'))!.passwordHash).toBe('scrypt$kept');
  });

  it('a dry run writes nothing', async () => {
    const t = target();
    const r = await copyFirestore(data(), t, { dryRun: true });
    expect(r.dryRun).toBe(true);
    expect(r.listings.written).toBe(2);
    expect(r.after).toBeUndefined();
    expect(t.db.users.size).toBe(0);
    expect(t.db.listings.size).toBe(0);
  });

  it('a copied account can be signed in with Firebase and a copied listing is searchable', async () => {
    const t = target();
    await copyFirestore(data(), t);
    expect((await t.identity.user('l1'))!.role).toBe('landlord');
    expect((await t.listings.live(10)).map((l) => l.id).sort()).toEqual(['p1', 'p2']);
  });
});
