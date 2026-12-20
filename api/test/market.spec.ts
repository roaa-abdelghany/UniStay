import * as fs from 'node:fs';
import * as path from 'node:path';
import { HttpsError } from '../src/common/errors';
import { UNIVERSITY_DOMAINS, applyChange, cairoDay, dayNumber, isUniversityEmail, validateRequest, validateReview, withReview } from '../src/market/rules';
import { DAY, NOW, makeWorld } from './harness';

type World = Awaited<ReturnType<typeof makeWorld>>;
let w: World;
let pid: string;
const code = (p: Promise<unknown>) => p.then(() => 'ok', (e: HttpsError) => e.code);
const place = { title: 'Sunny room', address: '12 Tahrir St', area: 'Dokki', university: 'Cairo University, Giza', monthlyRent: 3000, type: 'Private Room', gender: 'Any', photos: ['https://img.example.test/a.jpg'] };
const visit = (over: any = {}) => ({ propertyId: pid, kind: 'visit', date: '2026-12-25', timeSlot: '10:00 AM', ...over });
const move = (over: any = {}) => ({ propertyId: pid, kind: 'booking', date: '2026-12-25', timeSlot: 'Move-in', durationMonths: 6, ...over });
const stars = { security: 5, cleanliness: 4, electricity: 4, water: 5, landlord: 5, value: 4 };
const review = (over: any = {}) => ({ rating: 5, categories: stars, comment: 'Lovely place', ...over });

beforeEach(async () => {
  w = await makeWorld({ withGateway: false });
  w.db.listings.clear();
  pid = (await w.listings.create('owner', place)).id;
  w.notices.length = 0;
});

describe('dates and rules', () => {
  it('knows real days, and the Cairo day', () => {
    expect(dayNumber('2026-12-25')).toBe(20261225);
    for (const x of ['2026-02-30', '2026-13-01', '26-12-25', '2026-12-25T00:00', 5, null]) expect(dayNumber(x)).toBeNull();
    expect(cairoDay(Date.UTC(2026, 11, 20, 22, 30))).toBe(20261221);
    expect(cairoDay(NOW)).toBe(20261220);
  });

  it.each([
    [{ kind: 'stay' }], [{ date: '2026-12-19' }], [{ date: '2028-01-01' }], [{ date: 'soon' }], [{ timeSlot: '9:00 AM' }],
    [{ timeSlot: 'Move-in' }], [{ durationMonths: 3 }], [{ notes: 'x'.repeat(1001) }], [{ roomOption: 'x'.repeat(41) }],
  ])('refuses a visit request with %j', (bad) => {
    expect(() => validateRequest({ kind: 'visit', date: '2026-12-25', timeSlot: '10:00 AM', ...bad }, NOW)).toThrow(HttpsError);
  });

  it('accepts today, and a booking with 1 to 24 months', () => {
    expect(validateRequest({ kind: 'visit', date: '2026-12-20', timeSlot: '01:00 PM' }, NOW).date).toBe('2026-12-20');
    expect(validateRequest({ kind: 'booking', date: '2026-12-25', timeSlot: 'Move-in', durationMonths: 24 }, NOW).durationMonths).toBe(24);
    expect(() => validateRequest({ kind: 'booking', date: '2026-12-25', timeSlot: 'Move-in', durationMonths: 25 }, NOW)).toThrow();
  });

  it('who may change a request, and how', () => {
    const b = { status: 'Pending', kind: 'visit', date: '2026-12-25', timeSlot: '10:00 AM' };
    expect(applyChange(b, 'landlord', { status: 'Accepted' }, NOW)).toEqual({ status: 'Accepted' });
    expect(applyChange(b, 'student', { status: 'Cancelled' }, NOW)).toEqual({ status: 'Cancelled' });
    expect(applyChange({ ...b, status: 'Accepted' }, 'student', { date: '2026-12-26' }, NOW)).toEqual({ status: 'Pending', date: '2026-12-26', timeSlot: '10:00 AM' });
    expect(() => applyChange(b, 'student', { status: 'Accepted' }, NOW)).toThrow(/cancel/);
    expect(() => applyChange(b, 'landlord', { date: '2026-12-26' }, NOW)).toThrow(/Only the student/);
    expect(() => applyChange(b, 'landlord', { status: 'Pending' }, NOW)).toThrow();
    expect(() => applyChange({ ...b, status: 'Cancelled' }, 'landlord', { status: 'Accepted' }, NOW)).toThrow(/Cancelled/);
    expect(() => applyChange({ ...b, status: 'Accepted' }, 'landlord', { status: 'Accepted' }, NOW)).toThrow(/already/);
    expect(() => applyChange(b, 'student', { date: '2026-12-25' }, NOW)).toThrow(/Nothing changed/);
    expect(() => applyChange(b, 'student', { date: '2026-12-10' }, NOW)).toThrow(/passed/);
    const past = { ...b, date: '2026-12-10' };
    expect(() => applyChange(past, 'landlord', { status: 'Accepted' }, NOW)).toThrow(/passed/);
    expect(applyChange(past, 'landlord', { status: 'Rejected' }, NOW)).toEqual({ status: 'Rejected' });
    expect(applyChange(past, 'student', { status: 'Cancelled' }, NOW)).toEqual({ status: 'Cancelled' });
  });

  it('review input and the average', () => {
    expect(validateReview(review()).rating).toBe(5);
    for (const bad of [review({ rating: 0 }), review({ rating: 4.5 }), review({ comment: ' ' }), review({ comment: 'x'.repeat(1001) }),
      review({ categories: { ...stars, value: 6 } }), review({ categories: { ...stars, extra: 1 } }), review({ categories: { security: 5 } }), null]) {
      expect(() => validateReview(bad)).toThrow(HttpsError);
    }
    expect(withReview(0, 0, 5, 1)).toEqual({ rating: 5, reviewCount: 1 });
    expect(withReview(5, 1, 4, 1)).toEqual({ rating: 4.5, reviewCount: 2 });
    expect(withReview(4.5, 2, 4, -1)).toEqual({ rating: 5, reviewCount: 1 });
    expect(withReview(5, 1, 5, -1)).toEqual({ rating: 0, reviewCount: 0 });
  });
});

describe('asking to visit or book', () => {
  it('a student asks; the listing details are copied by the server and the landlord is told', async () => {
    const { id } = await w.market.request('student', visit({ propertyTitle: 'LIES', status: 'Accepted', landlordId: 'x', notes: ' hello ' }));
    expect(await w.marketStore.booking(id)).toMatchObject({
      status: 'Pending', propertyTitle: 'Sunny room', propertyRent: 3000, propertyPhoto: 'https://img.example.test/a.jpg', studentName: 'Sara Ali',
      landlordId: 'owner', studentId: 'student', notes: 'hello', updatedBy: 'student',
    });
    expect(w.notices.at(-1)).toMatchObject({ uid: 'owner', code: 'booking_request' });
  });

  it('only a signed-in, active student, for a shown listing that is not their own, within the limits', async () => {
    expect(await code(w.market.request(undefined, visit()))).toBe('unauthenticated');
    expect(await code(w.market.request('owner', visit()))).toBe('permission-denied');
    expect(await code(w.market.request('student', visit({ propertyId: 'missing' })))).toBe('not-found');
    expect(await code(w.market.request('student', { ...visit(), propertyId: undefined }))).toBe('invalid-argument');
    await w.listingStore.update(pid, { hidden: true });
    expect(await code(w.market.request('student', visit()))).toBe('not-found');
    await w.listingStore.update(pid, { hidden: false, paused: true });
    expect(await code(w.market.request('student', visit()))).toBe('not-found');
    await w.listingStore.update(pid, { paused: false });
    w.db.users.get('student')!.suspended = true;
    expect(await code(w.market.request('student', visit()))).toBe('permission-denied');
  });

  it('the same request twice is refused, and ten open requests is the most', async () => {
    await w.market.request('student', visit());
    expect(await code(w.market.request('student', visit()))).toBe('already-exists');
    for (let i = 1; i < 10; i++) await w.market.request('student', visit({ date: `2027-01-${String(i).padStart(2, '0')}` }));
    expect(await code(w.market.request('student', visit({ date: '2027-02-01' })))).toBe('resource-exhausted');
  });

  it('two requests at the same moment both land (nothing is lost)', async () => {
    await Promise.all([w.market.request('student', visit()), w.market.request('student2', visit())]);
    expect((await w.market.mine('owner')).length).toBe(2);
  });
});

describe('answering and changing', () => {
  let id: string;
  beforeEach(async () => { id = (await w.market.request('student', visit())).id; w.notices.length = 0; });

  it('the landlord accepts, the student is told, and each sees it in their list', async () => {
    await w.market.change('owner', id, { status: 'Accepted' });
    expect(await w.marketStore.booking(id)).toMatchObject({ status: 'Accepted', updatedBy: 'owner' });
    expect(w.notices.at(-1)).toMatchObject({ uid: 'student', code: 'booking_status', args: { status: 'Accepted' } });
    expect((await w.market.mine('student')).length).toBe(1);
    expect((await w.market.mine('owner')).length).toBe(1);
    expect((await w.market.mine('student2')).length).toBe(0);
  });

  it('strangers cannot see or change it; an administrator can read it', async () => {
    expect(await code(w.market.change('student2', id, { status: 'Cancelled' }))).toBe('permission-denied');
    expect(await code(w.market.change('other', id, { status: 'Accepted' }))).toBe('permission-denied');
    expect(await code(w.market.get('student2', id))).toBe('not-found');
    expect((await w.market.get('admin', id)).id).toBe(id);
    expect(await code(w.market.change('owner', 'missing', { status: 'Accepted' }))).toBe('not-found');
  });

  it('a visit time is given once: a second accept for the same day and time is refused', async () => {
    const other = (await w.market.request('student2', visit())).id;
    await w.market.change('owner', id, { status: 'Accepted' });
    expect(await code(w.market.change('owner', other, { status: 'Accepted' }))).toBe('failed-precondition');
    await w.market.change('owner', other, { status: 'Rejected' });
    await w.market.change('student', id, { status: 'Cancelled' });
    const third = (await w.market.request('student2', visit())).id;
    expect(await code(w.market.change('owner', third, { status: 'Accepted' }))).toBe('ok');
  });

  it('two accepts at the same moment: only one wins', async () => {
    const other = (await w.market.request('student2', visit())).id;
    const r = await Promise.all([w.market.change('owner', id, { status: 'Accepted' }).catch((e) => e), w.market.change('owner', other, { status: 'Accepted' }).catch((e) => e)]);
    expect(r.filter((x) => x instanceof HttpsError).length).toBe(1);
  });

  it('a student moving an accepted visit sends it back to waiting; the landlord cannot move it', async () => {
    await w.market.change('owner', id, { status: 'Accepted' });
    await w.market.change('student', id, { date: '2026-12-26', timeSlot: '03:00 PM' });
    expect(await w.marketStore.booking(id)).toMatchObject({ status: 'Pending', date: '2026-12-26', timeSlot: '03:00 PM' });
    expect(await code(w.market.change('owner', id, { timeSlot: '05:00 PM' }))).toBe('permission-denied');
  });

  it('a closed request stays closed', async () => {
    await w.market.change('student', id, { status: 'Cancelled' });
    expect(await code(w.market.change('owner', id, { status: 'Accepted' }))).toBe('failed-precondition');
    expect(await code(w.market.change('student', id, { status: 'Cancelled' }))).toBe('failed-precondition');
  });
});

describe('stays and reviews', () => {
  const stay = async (when = '2026-12-25') => {
    const { id } = await w.market.request('student', move({ date: when }));
    await w.market.change('owner', id, { status: 'Accepted' });
    return id;
  };

  it('accepting a booking makes a stay; cancelling before it begins removes it', async () => {
    const id = await stay();
    expect(await w.marketStore.tx('x', (t) => t.stay(`${pid}__student`))).toMatchObject({ fromDay: 20261225, studentId: 'student' });
    await w.market.change('student', id, { status: 'Cancelled' });
    expect(await w.marketStore.tx('x', (t) => t.stay(`${pid}__student`))).toBeNull();
  });

  it('a visit never makes a stay', async () => {
    const { id } = await w.market.request('student', visit());
    await w.market.change('owner', id, { status: 'Accepted' });
    expect(await w.marketStore.tx('x', (t) => t.stay(`${pid}__student`))).toBeNull();
  });

  it('no review before the stay begins, none without a stay', async () => {
    expect(await code(w.market.review('student', pid, review()))).toBe('permission-denied');
    await stay();
    expect(await code(w.market.review('student', pid, review()))).toBe('permission-denied');
    w.clock.now += 6 * DAY;
    expect(await code(w.market.review('student', pid, review()))).toBe('ok');
    expect(await code(w.market.review('student2', pid, review()))).toBe('permission-denied');
    expect(await code(w.market.review('owner', pid, review()))).toBe('permission-denied');
  });

  it('one review each, the listing rating follows, and removing it puts the rating back', async () => {
    await stay();
    w.clock.now += 6 * DAY;
    await w.market.review('student', pid, review({ rating: 5 }));
    expect(await code(w.market.review('student', pid, review()))).toBe('already-exists');
    expect(await w.listingStore.get(pid)).toMatchObject({ rating: 5, reviewCount: 1 });
    const { id } = await w.market.request('student2', move({ date: '2026-12-26' }));
    await w.market.change('owner', id, { status: 'Accepted' });
    w.clock.now += 2 * DAY;
    await w.market.review('student2', pid, review({ rating: 4 }));
    expect(await w.listingStore.get(pid)).toMatchObject({ rating: 4.5, reviewCount: 2 });
    const list = await w.market.reviews('student', pid);
    expect(list.map((r) => r.userName).sort()).toEqual(['Mona Adel', 'Sara Ali']);
    expect(await code(w.market.removeReview('student2', pid, 'student'))).toBe('permission-denied');
    await w.market.removeReview('student', pid, 'student');
    expect(await w.listingStore.get(pid)).toMatchObject({ rating: 4, reviewCount: 1 });
    await w.market.removeReview('admin', pid, 'student2');
    expect(await w.listingStore.get(pid)).toMatchObject({ rating: 0, reviewCount: 0 });
    expect(await code(w.market.removeReview('admin', pid, 'student2'))).toBe('not-found');
    expect(await code(w.market.reviews(undefined, pid))).toBe('unauthenticated');
  });

  it('bad review input is refused before anything is written', async () => {
    await stay();
    w.clock.now += 6 * DAY;
    expect(await code(w.market.review('student', pid, review({ rating: 9 })))).toBe('invalid-argument');
    expect((await w.market.reviews('student', pid)).length).toBe(0);
  });
});

describe('favourites', () => {
  it('save, list without the phone, hide when the listing is hidden, remove', async () => {
    await w.listingStore.update(pid, { landlordPhone: '+20 100 000 0000' });
    expect(await code(w.market.favourite('student', 'missing'))).toBe('not-found');
    await w.market.favourite('student', pid);
    await w.market.favourite('student', pid);
    const list = await w.market.favourites('student');
    expect(list.length).toBe(1);
    expect(list[0].landlordPhone).toBeUndefined();
    expect((await w.market.favourites('student2')).length).toBe(0);
    await w.listingStore.update(pid, { hidden: true });
    expect((await w.market.favourites('student')).length).toBe(0);
    await w.listingStore.update(pid, { hidden: false });
    await w.market.unfavourite('student', pid);
    expect((await w.market.favourites('student')).length).toBe(0);
    expect(await code(w.market.favourites(undefined))).toBe('unauthenticated');
  });
});

describe('university mail, rejection reasons and the review check', () => {
  it('knows student addresses, subdomains, and not look-alikes', () => {
    expect(isUniversityEmail('Sara@CU.edu.eg')).toBe(true);
    expect(isUniversityEmail('x@eng.cu.edu.eg')).toBe(true);
    expect(isUniversityEmail('x@evilcu.edu.eg')).toBe(false);
    expect(isUniversityEmail('x@gmail.com')).toBe(false);
    expect(isUniversityEmail(undefined)).toBe(false);
  });

  it('keeps the same domain list as the security rules', () => {
    const rules = fs.readFileSync(path.join(__dirname, '..', '..', 'firestore.rules'), 'utf8');
    const list = /matches\(\s*'\[\^@\]\+@\(\[a-z0-9-\]\+\[\.\]\)\*\(([^)]*)\)'/.exec(rules)![1].split('|').map((d) => d.replace(/\[\.\]/g, '.'));
    expect([...UNIVERSITY_DOMAINS].sort()).toEqual([...list].sort());
  });

  it('a rejection carries a reason and a short note; nothing else may', async () => {
    const { id } = await w.market.request('student', visit());
    expect(await code(w.market.change('owner', id, { status: 'Rejected', rejectReason: 'nope' }))).toBe('invalid-argument');
    expect(await code(w.market.change('owner', id, { status: 'Rejected', rejectNote: 'x'.repeat(301) }))).toBe('invalid-argument');
    expect(await code(w.market.change('owner', id, { status: 'Accepted', rejectReason: 'full' }))).toBe('invalid-argument');
    await w.market.change('owner', id, { status: 'Rejected', rejectReason: 'full', rejectNote: '  Try next month  ' });
    expect(await w.marketStore.booking(id)).toMatchObject({ status: 'Rejected', rejectReason: 'full', rejectNote: 'Try next month' });
    const again = (await w.market.request('student', visit({ timeSlot: '11:00 AM' }))).id;
    expect(await code(w.market.change('student', again, { status: 'Cancelled', rejectReason: 'full' }))).toBe('invalid-argument');
  });

  it('a request is marked verified only with a confirmed university address', async () => {
    w.store.users.set('uni', { id: 'uni', role: 'student', name: 'Uni', email: 'uni@cu.edu.eg', phone: '', suspended: false });
    const asked = async (uid: string, verified: boolean, slot: string) => (await w.marketStore.booking((await w.market.request(uid, visit({ timeSlot: slot }), verified)).id))!.studentVerified;
    expect(await asked('uni', true, '10:00 AM')).toBe(true);
    expect(await asked('uni', false, '11:00 AM')).toBe(false);
    expect(await asked('student', true, '01:00 PM')).toBe(false);
  });

  it('can-review: no stay, then a stay that has begun, then already reviewed', async () => {
    expect(await w.market.canReview('student', pid)).toEqual({ canReview: false });
    await w.marketStore.tx('x', (t) => t.putStay(`${pid}__student`, { propertyId: pid, studentId: 'student', landlordId: 'owner', fromDay: 20261201 }));
    expect(await w.market.canReview('student', pid)).toEqual({ canReview: true });
    await w.market.review('student', pid, review(), true);
    expect(await w.market.canReview('student', pid)).toEqual({ canReview: false });
    expect(await code(w.market.canReview(undefined, pid))).toBe('unauthenticated');
  });
});
