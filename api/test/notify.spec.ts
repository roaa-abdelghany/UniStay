import { FirestoreNotifier, NoticeSink, noticeId } from '../src/notify/firestore.notifier';
import { makeWorld } from './harness';

class FakeSink implements NoticeSink {
  docs = new Map<string, Record<string, unknown>>();
  fail = false;
  async create(id: string, doc: Record<string, unknown>) {
    if (this.fail) throw new Error('firestore is down');
    if (this.docs.has(id)) return false;
    this.docs.set(id, doc);
    return true;
  }
}

describe('telling people through Firestore', () => {
  it('writes one document per event, with who, what and the words to fill in', async () => {
    const sink = new FakeSink();
    const n = new FirestoreNotifier(sink, () => 123);
    await n.tell({ uid: 'u1', eventId: 'booking-new-b1', code: 'booking_request', args: { student: 'Sara' } });
    expect(sink.docs.get('booking-new-b1')).toEqual({ uid: 'u1', code: 'booking_request', args: { student: 'Sara' }, createdAt: 123 });
  });

  it('telling the same event twice writes once', async () => {
    const sink = new FakeSink();
    const n = new FirestoreNotifier(sink);
    const notice = { uid: 'u1', eventId: 'e1', code: 'order_paid', args: {} };
    await n.tell(notice);
    await n.tell({ ...notice, args: { changed: 'x' } });
    expect(sink.docs.size).toBe(1);
    expect(sink.docs.get('e1')!.args).toEqual({});
  });

  it('a failure is logged, never thrown: the request that caused it is already saved', async () => {
    const sink = new FakeSink();
    sink.fail = true;
    const log = jest.fn();
    await expect(new FirestoreNotifier(sink, Date.now, log).tell({ uid: 'u', eventId: 'e', code: 'order_paid', args: {} })).resolves.toBeUndefined();
    expect(log).toHaveBeenCalledTimes(1);
  });

  it('makes event ids safe as document ids', () => {
    expect(noticeId('plan-expiring-u1-1700-7')).toBe('plan-expiring-u1-1700-7');
    expect(noticeId('a/b c?d')).toBe('a_b_c_d');
    expect(noticeId('x'.repeat(500)).length).toBe(200);
  });
});

describe('what a booking says to each side', () => {
  it('a request tells the student it was sent and the landlord it arrived, both able to open it', async () => {
    const w = await makeWorld({ withGateway: false });
    w.db.listings.clear();
    const pid = (await w.listings.create('owner', { title: 'Sunny room', address: '12 Tahrir St', area: 'Dokki', university: 'Cairo University, Giza', monthlyRent: 3000, type: 'Private Room', gender: 'Any' })).id;
    w.notices.length = 0;
    const { id } = await w.market.request('student', { propertyId: pid, kind: 'booking', date: '2026-12-25', timeSlot: 'Move-in', durationMonths: 6 });
    expect(w.notices).toEqual([
      expect.objectContaining({ uid: 'student', code: 'booking_asked', args: expect.objectContaining({ kind: 'booking', bookingId: id, property: 'Sunny room' }) }),
      expect.objectContaining({ uid: 'owner', code: 'booking_request', args: expect.objectContaining({ kind: 'booking', bookingId: id, student: 'Sara Ali', time: 'Move-in' }) }),
    ]);
    w.notices.length = 0;
    await w.market.change('owner', id, { status: 'Rejected', rejectReason: 'full' });
    expect(w.notices.at(-1)).toMatchObject({ uid: 'student', code: 'booking_status', args: { status: 'Rejected', bookingId: id } });
  });
});
