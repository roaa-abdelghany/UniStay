import { HttpsError } from '../src/common/errors';
import { searchListings, spreadFeatured, validateListing } from '../src/listings/rules';
import { makeWorld } from './harness';

type World = Awaited<ReturnType<typeof makeWorld>>;
let w: World;
beforeEach(async () => {
  w = await makeWorld({ withGateway: false });
  w.db.listings.clear();
});
const code = (p: Promise<unknown>) => p.then(() => 'ok', (e: HttpsError) => e.code);

const good = {
  title: 'Sunny room near campus', address: '12 Tahrir St', area: 'Dokki', university: 'Cairo University, Giza',
  monthlyRent: 3000, type: 'Private Room', gender: 'Any', landlordPhone: '+20 100 000 0000',
  photos: ['https://img.example.test/a.jpg'], amenities: ['WiFi'],
};

describe('what an owner may send', () => {
  it('a new listing needs the main fields; unknown and server-only fields are dropped', () => {
    const v = validateListing({ ...good, featured: true, hidden: false, paused: true, rating: 5, landlordId: 'x', evil: 1 }, { partial: false });
    expect(Object.keys(v).sort()).toEqual(['address', 'amenities', 'area', 'gender', 'landlordPhone', 'monthlyRent', 'photos', 'title', 'type', 'university']);
    for (const k of ['title', 'address', 'area', 'university', 'monthlyRent', 'type', 'gender']) {
      const { [k]: _gone, ...rest } = good as any;
      expect(() => validateListing(rest, { partial: false })).toThrow();
    }
  });

  it.each([
    [{ monthlyRent: -1 }], [{ monthlyRent: 1.5 }], [{ monthlyRent: 2_000_000 }], [{ type: 'Castle' }], [{ gender: 'x' }],
    [{ title: 'ab' }], [{ photos: ['http://insecure.test/a.jpg'] }], [{ photos: ['javascript:alert(1)'] }],
    [{ photos: Array(31).fill('https://a.test/x.jpg') }], [{ landlordPhone: 'call me' }], [{ lat: 100 }], [{ distanceKm: -2 }],
    [{ amenities: 'WiFi' }], [{ rooms: 99 }], [{ nearbyServices: ['Metro'] }], [{ nearbyServices: [{ name: 'x', type: 'metro' }] }],
  ])('refuses %j', (bad) => {
    expect(() => validateListing({ ...good, ...bad }, { partial: false })).toThrow(HttpsError);
  });

  it('nearby services take the apps\' shape', () => {
    const v = validateListing({ ...good, nearbyServices: [{ name: ' Metro ', type: 'metro', distance: ' 5 min ', extra: 1 }] }, { partial: false });
    expect(v.nearbyServices).toEqual([{ name: 'Metro', type: 'metro', distance: '5 min' }]);
  });

  it('an edit takes any subset, but not nothing', () => {
    expect(validateListing({ monthlyRent: 2500 }, { partial: true })).toEqual({ monthlyRent: 2500 });
    expect(() => validateListing({}, { partial: true })).toThrow();
    expect(() => validateListing({ featured: true }, { partial: true })).toThrow();
  });

  it('the free-from day is a real yyyy-mm-dd day, or null to clear it', () => {
    expect(validateListing({ availableFrom: '2027-02-01' }, { partial: true })).toEqual({ availableFrom: '2027-02-01' });
    expect(validateListing({ availableFrom: null }, { partial: true })).toEqual({ availableFrom: null });
    for (const bad of ['2027-02-30', '1/2/2027', '', 20270201]) {
      expect(() => validateListing({ availableFrom: bad }, { partial: true })).toThrow(HttpsError);
    }
  });
});

describe('creating and editing', () => {
  it('only a landlord lists; the server sets who owns it and the fields no owner may set', async () => {
    expect(await code(w.listings.create(undefined, good))).toBe('unauthenticated');
    expect(await code(w.listings.create('student', good))).toBe('permission-denied');
    const { id } = await w.listings.create('owner', { ...good, featured: true, hidden: true, landlordId: 'other', rating: 5 });
    const l = (await w.listingStore.get(id))!;
    expect(l).toMatchObject({ landlordId: 'owner', landlordName: 'Omar Hassan', featured: false, hidden: false, paused: false, rating: 0 });
  });

  it('the owner edits; nobody else does; the server-only fields cannot be edited', async () => {
    const { id } = await w.listings.create('owner', good);
    await w.listings.update('owner', id, { monthlyRent: 2800 });
    expect((await w.listingStore.get(id))!.monthlyRent).toBe(2800);
    expect(await code(w.listings.update('other', id, { monthlyRent: 1 }))).toBe('permission-denied');
    expect(await code(w.listings.update('owner', id, { featured: true }))).toBe('invalid-argument');
    await w.listings.update('owner', id, { monthlyRent: 2700, featured: true, paused: true, landlordId: 'other' });
    expect(await w.listingStore.get(id)).toMatchObject({ monthlyRent: 2700, featured: false, paused: false, landlordId: 'owner' });
  });

  it('the owner or an administrator deletes; a stranger cannot', async () => {
    const { id } = await w.listings.create('owner', good);
    expect(await code(w.listings.remove('other', id))).toBe('permission-denied');
    expect(await code(w.listings.remove('owner', 'missing'))).toBe('not-found');
    await w.listings.remove('admin', id);
    expect(await w.listingStore.get(id)).toBeNull();
  });
});

describe('who sees what', () => {
  it('students see a live listing without the owner phone; the owner and an administrator see all of it', async () => {
    const { id } = await w.listings.create('owner', good);
    expect((await w.listings.get('student', id)).landlordPhone).toBeUndefined();
    expect((await w.listings.get(undefined, id)).title).toBe(good.title);
    expect((await w.listings.get('owner', id)).landlordPhone).toBe(good.landlordPhone);
    expect((await w.listings.get('admin', id)).landlordPhone).toBe(good.landlordPhone);
  });

  it('a hidden or paused listing is not found for students, and is out of search, but the owner still sees it', async () => {
    const { id } = await w.listings.create('owner', good);
    await w.listings.setHidden('admin', id, true);
    expect(await code(w.listings.get('student', id))).toBe('not-found');
    expect((await w.listings.search({})).total).toBe(0);
    expect((await w.listings.get('owner', id)).hidden).toBe(true);
    expect((await w.listings.mine('owner')).length).toBe(1);
    expect(await code(w.listings.setHidden('owner', id, false))).toBe('permission-denied');
    await w.listings.setHidden('admin', id, false);
    await w.listingStore.update(id, { paused: true, pausedReason: 'slots' });
    expect(await code(w.listings.get('student', id))).toBe('not-found');
  });
});

describe('listing inspections', () => {
  it('staff may mark and clear an inspection only for the details they reviewed', async () => {
    const { id } = await w.listings.create('owner', good);
    const expected = { title: good.title, address: good.address, university: good.university, lat: null, lng: null };
    const today = new Date(w.clock.now).toISOString().slice(0, 10);
    expect(await code(w.listings.setInspection('owner', id, {
      expected, inspection: { date: today, note: ' Verified ' },
    }))).toBe('permission-denied');

    await w.listings.setInspection('admin', id, { expected, inspection: { date: today, note: ' Verified ' } });
    expect((await w.listingStore.get(id))?.inspection).toMatchObject({ date: today, note: 'Verified', at: w.clock.now });

    await w.listingStore.update(id, { address: '13 Tahrir St' });
    expect(await code(w.listings.setInspection('admin', id, { expected, inspection: null }))).toBe('listingChanged');
    expect(await code(w.listings.setInspection('admin', id, {
      expected: { ...expected, lat: 30, lng: 31 }, inspection: null,
    }))).toBe('listingChanged');
    await w.listings.setInspection('admin', id, {
      expected: { ...expected, address: '13 Tahrir St' }, inspection: null,
    });
    expect((await w.listingStore.get(id))?.inspection).toBeUndefined();
    expect(await code(w.listings.setInspection('admin', 'missing', { expected, inspection: null }))).toBe('listingUnavailable');
  });

  it('rejects an invalid date or oversized note', async () => {
    const { id } = await w.listings.create('owner', good);
    const expected = { title: good.title, address: good.address, university: good.university, lat: null, lng: null };
    for (const changedExpected of [
      { ...expected, lat: 30 },
      { ...expected, lat: 91, lng: 0 },
      { ...expected, lat: 0, lng: -181 },
    ]) {
      expect(await code(w.listings.setInspection('admin', id, {
        expected: changedExpected, inspection: null,
      }))).toBe('invalid-argument');
    }
    for (const inspection of [
      { date: '2026-02-30', note: '' },
      { date: new Date(w.clock.now + 24 * 60 * 60 * 1000).toISOString().slice(0, 10), note: '' },
      { date: new Date(w.clock.now).toISOString().slice(0, 10), note: '   ' },
      { date: new Date(w.clock.now).toISOString().slice(0, 10), note: 'x'.repeat(201) },
    ]) {
      expect(await code(w.listings.setInspection('admin', id, { expected, inspection }))).toBe('invalid-argument');
    }
  });
});

describe('searching', () => {
  const L = (id: string, over: any = {}) => ({ id, title: `Room ${id}`, area: 'Dokki', university: 'Cairo University, Giza', monthlyRent: 3000, type: 'Private Room', gender: 'Any', furnished: false, createdAt: 100, ...over });

  it('filters by university, type, gender (Any fits everyone), furnishing, rent and words', () => {
    const all = [
      L('a'), L('b', { university: 'Ain Shams University', monthlyRent: 2000 }), L('c', { gender: 'Female', furnished: true, type: 'Apartment' }),
      L('d', { gender: 'Male' }), L('e', { title: 'Garden flat', area: 'Maadi', monthlyRent: 5000 }),
    ];
    const ids = (f: any) => searchListings(all, { sort: 'newest', ...f }).items.map((x) => x.id).sort();
    expect(ids({ university: 'Ain Shams University' })).toEqual(['b']);
    expect(ids({ type: 'Apartment' })).toEqual(['c']);
    expect(ids({ gender: 'Female' })).toEqual(['a', 'b', 'c', 'e']);
    expect(ids({ furnished: true })).toEqual(['c']);
    expect(ids({ minRent: 2500, maxRent: 3500 })).toEqual(['a', 'c', 'd']);
    expect(ids({ q: 'garden' })).toEqual(['e']);
    expect(ids({ q: 'MAADI' })).toEqual(['e']);
  });

  it('filters by rooms, distance, amenities and featured; sorts by distance and rating', () => {
    const all = [
      L('a', { rooms: 1, distanceKm: 2, amenities: ['WiFi'], rating: 3, reviewCount: 1 }),
      L('b', { rooms: 3, distanceKm: 0.5, amenities: ['WiFi', 'AC'], featured: true, rating: 4.5, reviewCount: 9 }),
      L('c', { rooms: 2, amenities: [], rating: 4.5, reviewCount: 2 }),
    ];
    const ids = (f: any) => searchListings(all, f).items.map((x) => x.id);
    expect(ids({ minRooms: 2, sort: 'newest' }).sort()).toEqual(['b', 'c']);
    expect(ids({ maxDistance: 1 })).toEqual(['b']);
    expect(ids({ maxDistance: 5 }).sort()).toEqual(['a', 'b']);
    expect(ids({ amenities: ['WiFi', 'AC'] })).toEqual(['b']);
    expect(ids({ amenities: ['WiFi'], sort: 'newest' }).sort()).toEqual(['a', 'b']);
    expect(ids({ featured: true })).toEqual(['b']);
    expect(ids({ featured: false, sort: 'newest' }).sort()).toEqual(['a', 'c']);
    expect(ids({ sort: 'distance' })).toEqual(['b', 'a', 'c']);
    expect(ids({ sort: 'rating' })).toEqual(['b', 'c', 'a']);
  });

  it('filters by move-in day: a named day opens the listing from then, otherwise only a full one is out', () => {
    const all = [
      L('a'), L('b', { availability: 'Fully Booked' }), L('c', { availability: 'Fully Booked', availableFrom: '2027-02-01' }),
      L('d', { availableFrom: '2027-03-01' }),
    ];
    const ids = (moveIn: string) => searchListings(all, { sort: 'newest', moveIn }).items.map((x) => x.id).sort();
    expect(ids('2027-01-15')).toEqual(['a']);
    expect(ids('2027-02-01')).toEqual(['a', 'c']);
    expect(ids('2027-03-10')).toEqual(['a', 'c', 'd']);
  });

  it('leaves out a listing its owner paused, as one the plan paused', () => {
    const all = [L('a'), L('b', { pausedByOwner: true }), L('c', { paused: true })];
    expect(searchListings(all, { sort: 'newest' }).items.map((x) => x.id)).toEqual(['a']);
    expect(validateListing({ pausedByOwner: true, paused: false }, { partial: true })).toEqual({ pausedByOwner: true });
  });

  it('sorts by price and newest, and pages', () => {
    const all = [L('a', { monthlyRent: 300, createdAt: 1 }), L('b', { monthlyRent: 100, createdAt: 3 }), L('c', { monthlyRent: 200, createdAt: 2 })];
    expect(searchListings(all, { sort: 'priceAsc' }).items.map((x) => x.id)).toEqual(['b', 'c', 'a']);
    expect(searchListings(all, { sort: 'priceDesc' }).items.map((x) => x.id)).toEqual(['a', 'c', 'b']);
    expect(searchListings(all, { sort: 'newest' }).items.map((x) => x.id)).toEqual(['b', 'c', 'a']);
    const page = searchListings(all, { sort: 'newest', limit: 1, offset: 1 });
    expect([page.total, page.items.map((x) => x.id)]).toEqual([3, ['c']]);
    expect(searchListings(all, { limit: 5000 }).items.length).toBe(3);
  });

  it('recommended puts at most one featured listing in every four, never above an exact title match', () => {
    const feat = Array.from({ length: 5 }, (_, i) => L(`f${i}`, { featured: true, createdAt: 50 - i }));
    const plain = Array.from({ length: 10 }, (_, i) => L(`n${i}`, { createdAt: 40 - i }));
    const out = searchListings([...plain, ...feat], { sort: 'recommended', limit: 100 }).items.map((x) => x.id);
    for (let s = 0; s + 4 <= 12; s += 4) expect(out.slice(s, s + 4).filter((id) => id.startsWith('f')).length).toBeLessThanOrEqual(1);
    expect(out[0]).toBe('f0');
    const exact = searchListings([...plain, ...feat, L('x', { title: 'garden' })], { q: 'garden', sort: 'recommended' }).items;
    expect(exact[0].id).toBe('x');
    expect(searchListings([L('p', { featured: true }), L('q', { title: 'Room q extra' })], { q: 'room q' }).items[0].id).toBe('q');
  });

  it('spreadFeatured keeps everything and fills with featured ones when nothing else is left', () => {
    const list = [{ id: 1, featured: true }, { id: 2, featured: true }, { id: 3, featured: true }, { id: 4 }];
    expect(spreadFeatured(list).map((x) => x.id)).toEqual([1, 4, 2, 3]);
    expect(spreadFeatured([{ id: 1, featured: false }, { id: 2, featured: false }]).map((x) => x.id)).toEqual([1, 2]);
  });

  it('through the service: students never get hidden listings or the phone', async () => {
    await w.listings.create('owner', good);
    const { id } = await w.listings.create('owner', { ...good, title: 'Second place' });
    await w.listings.setHidden('admin', id, true);
    const r = await w.listings.search({ q: 'place' });
    expect(r.total).toBe(0);
    const all = await w.listings.search({});
    expect(all.items.map((x: any) => x.landlordPhone)).toEqual([undefined]);
  });
});

describe('the owner\'s phone number and views', () => {
  it('shared with the owner, staff and a student whose visit was accepted; refused to others', async () => {
    const { id } = await w.listings.create('owner', good);
    expect(await w.listings.contact('owner', id)).toEqual({ phone: good.landlordPhone });
    expect((await w.listings.contact('admin', id)).phone).toBe(good.landlordPhone);
    expect(await code(w.listings.contact('student', id))).toBe('permission-denied');
    expect(await code(w.listings.contact(undefined, id))).toBe('unauthenticated');
    expect(await code(w.listings.contact('owner', 'missing'))).toBe('not-found');
    const { id: b } = await w.market.request('student', { propertyId: id, kind: 'visit', date: '2026-12-25', timeSlot: '10:00 AM' });
    expect(await code(w.listings.contact('student', id))).toBe('permission-denied');
    await w.market.change('owner', b, { status: 'Accepted' });
    expect((await w.listings.contact('student', id)).phone).toBe(good.landlordPhone);
    expect(await code(w.listings.contact('student2', id))).toBe('permission-denied');
  });

  it('counts a view once per person, never the owner, nothing for hidden listings', async () => {
    const { id } = await w.listings.create('owner', good);
    expect(await w.listings.view('student', id)).toEqual({ counted: true });
    expect(await w.listings.view('student', id)).toEqual({ counted: false });
    expect(await w.listings.view('student2', id)).toEqual({ counted: true });
    expect(await w.listings.view('owner', id)).toEqual({ counted: false });
    expect((await w.listingStore.get(id))!.views).toBe(2);
    await w.listingStore.update(id, { hidden: true });
    expect(await w.listings.view('admin', id)).toEqual({ counted: false });
    expect(await code(w.listings.view(undefined, id))).toBe('unauthenticated');
  });
});
