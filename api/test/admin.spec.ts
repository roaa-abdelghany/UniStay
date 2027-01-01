import { HttpsError } from '../src/common/errors';
import { makeWorld } from './harness';

type World = Awaited<ReturnType<typeof makeWorld>>;
let w: World;
let pid: string;
const code = (p: Promise<unknown>) => p.then(() => 'ok', (e: HttpsError) => e.code);
const place = { title: 'Sunny room', address: '12 Tahrir St', area: 'Dokki', university: 'Cairo University, Giza', monthlyRent: 3000, type: 'Private Room', gender: 'Any' };

beforeEach(async () => {
  w = await makeWorld({ withGateway: false });
  w.db.listings.clear();
  pid = (await w.listings.create('owner', place)).id;
});

describe('reports', () => {
  it('a person reports a listing once; not their own; with a reason', async () => {
    expect(await code(w.admin.report(undefined, pid, 'spam'))).toBe('unauthenticated');
    expect(await code(w.admin.report('student', 'missing', 'spam'))).toBe('not-found');
    expect(await code(w.admin.report('owner', pid, 'spam'))).toBe('failed-precondition');
    for (const bad of ['', '  ', 5, 'x'.repeat(201)]) expect(await code(w.admin.report('student', pid, bad))).toBe('invalid-argument');
    expect(await w.admin.report('student', pid, ' Fake photos ')).toEqual({ id: `${pid}__student` });
    expect(await code(w.admin.report('student', pid, 'again'))).toBe('already-exists');
    expect(await code(w.admin.report('student2', pid, 'also'))).toBe('ok');
  });

  it('staff list and settle them; nobody else', async () => {
    await w.admin.report('student', pid, 'Fake photos');
    expect(await code(w.admin.reports('student'))).toBe('permission-denied');
    expect(await w.admin.reports('admin', 'open')).toEqual([expect.objectContaining({ reason: 'Fake photos', propertyTitle: 'Sunny room', landlordId: 'owner', status: 'open' })]);
    expect(await code(w.admin.reports('admin', 'weird'))).toBe('invalid-argument');
    const id = `${pid}__student`;
    expect(await code(w.admin.resolveReport('student', id, 'resolved'))).toBe('permission-denied');
    expect(await code(w.admin.resolveReport('admin', id, 'open'))).toBe('invalid-argument');
    expect(await code(w.admin.resolveReport('admin', 'nope', 'resolved'))).toBe('not-found');
    await w.admin.resolveReport('admin', id, 'resolved');
    expect((await w.admin.reports('admin', 'open')).length).toBe(0);
    expect((await w.admin.reports('admin', 'resolved'))[0]).toMatchObject({ resolvedBy: 'admin' });
  });

  it('only administrators can delete a reported booking', async () => {
    const id = (await w.market.request('student', {
      propertyId: pid, kind: 'visit', date: '2026-12-25', timeSlot: '10:00 AM',
    })).id;
    expect(await code(w.admin.deleteBooking('student', id))).toBe('permission-denied');
    expect(await code(w.admin.deleteBooking('admin', 'missing'))).toBe('not-found');
    expect(await w.admin.deleteBooking('admin', id)).toEqual({ id, status: 'deleted' });
    expect(await w.market.findBooking(id)).toBeNull();
  });
});

describe('people', () => {
  it('staff search accounts without password hashes; suspending stops them acting', async () => {
    w.db.users.get('student')!.passwordHash = 'scrypt$secret';
    expect(await code(w.admin.users('student'))).toBe('permission-denied');
    const detail = await w.admin.user('admin', 'student');
    expect(detail).toMatchObject({ id: 'student', name: 'Sara Ali', suspended: false });
    expect(detail).not.toHaveProperty('passwordHash');
    expect(await code(w.admin.user('student', 'student'))).toBe('permission-denied');
    expect(await code(w.admin.user('admin', 'missing'))).toBe('not-found');
    const found = await w.admin.users('admin', 'sara');
    expect(found.map((u) => u.id)).toEqual(['student']);
    expect(JSON.stringify(found)).not.toContain('scrypt');
    expect((await w.admin.users('admin', '0100')).map((u) => u.id).sort()).toEqual(['other', 'owner']);
    expect((await w.admin.users('admin', '')).length).toBeGreaterThanOrEqual(5);
    expect((await w.admin.users('admin', '', 2)).length).toBe(2);
    expect(await code(w.admin.setSuspended('admin', 'student', true))).toBe('invalid-argument');
    expect(await code(w.admin.setSuspended('admin', 'student', true, '  '))).toBe('invalid-argument');
    await w.admin.setSuspended('admin', 'student', true, 'Repeated spam');
    expect(await w.admin.user('admin', 'student')).toMatchObject({
      suspended: true, suspensionReason: 'Repeated spam', suspensionAdminId: 'admin', suspendedAt: w.clock.now,
    });
    expect(await code(w.market.request('student', { propertyId: pid, kind: 'visit', date: '2026-12-25', timeSlot: '10:00 AM' }))).toBe('permission-denied');
    await w.admin.setSuspended('admin', 'student', false);
    expect(await w.admin.user('admin', 'student')).toMatchObject({ suspended: false });
    expect(await w.admin.user('admin', 'student')).not.toHaveProperty('suspensionReason');
    expect(await code(w.market.request('student', { propertyId: pid, kind: 'visit', date: '2026-12-25', timeSlot: '10:00 AM' }))).toBe('ok');
  });

  it('cannot suspend yourself, an administrator, nobody, or with a non-boolean', async () => {
    expect(await code(w.admin.setSuspended('admin', 'admin', true))).toBe('failed-precondition');
    w.db.admins.add('owner');
    expect(await code(w.admin.setSuspended('admin', 'owner', true))).toBe('permission-denied');
    expect(await code(w.admin.setSuspended('admin', 'nobody', true, 'Policy violation'))).toBe('not-found');
    expect(await code(w.admin.setSuspended('admin', 'student', 'yes'))).toBe('invalid-argument');
    expect(await code(w.admin.setSuspended('admin', 'student', true, 'x'.repeat(501)))).toBe('invalid-argument');
    expect(await code(w.admin.setSuspended('student', 'student2', true))).toBe('permission-denied');
  });
});

describe('numbers for the dashboard', () => {
  it('counts people, listings, requests, reports and tickets', async () => {
    await w.market.request('student', { propertyId: pid, kind: 'visit', date: '2026-12-25', timeSlot: '10:00 AM' });
    await w.admin.report('student', pid, 'x');
    await w.support.open('student', { subject: 'Help', category: 'other', text: 'hi' });
    await w.listingStore.update(pid, { featured: true });
    expect(await code(w.admin.stats('student'))).toBe('permission-denied');
    expect(await w.admin.stats('admin')).toEqual({
      users: { student: 2, landlord: 2, admin: 1, suspended: 0 },
      listings: { total: 1, hidden: 0, paused: 0, featured: 1 },
      bookings: { Pending: 1 }, openReports: 1, openTickets: 1, answeredTickets: 0,
    });
  });
});
