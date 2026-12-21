import { HttpsError } from '../src/common/errors';
import { MAX_MESSAGES_PER_MINUTE } from '../src/chat/chat.service';
import { withBedReturned, withBedTaken } from '../src/market/rules';
import { DAY, makeWorld } from './harness';

type World = Awaited<ReturnType<typeof makeWorld>>;
let w: World;
let pid: string;
const code = (p: Promise<unknown>) => p.then(() => 'ok', (e: HttpsError) => e.code);
const place = { title: 'Sunny room', address: '12 Tahrir St', area: 'Dokki', university: 'Cairo University, Giza', monthlyRent: 3000, type: 'Private Room', gender: 'Any' };
const move = (over: any = {}) => ({ propertyId: pid, kind: 'booking', date: '2026-12-25', timeSlot: 'Move-in', ...over });

beforeEach(async () => {
  w = await makeWorld({ withGateway: false });
  w.db.listings.clear();
  pid = (await w.listings.create('owner', place)).id;
  w.notices.length = 0;
});

describe('beds', () => {
  it('the bed rules', () => {
    expect(withBedTaken({})).toEqual({});
    expect(withBedTaken({ availableBeds: 3 })).toEqual({ availableBeds: 2 });
    expect(withBedTaken({ availableBeds: 2, availability: 'Available' })).toEqual({ availableBeds: 1, availability: 'Few spaces left' });
    expect(withBedTaken({ availableBeds: 1 })).toEqual({ availableBeds: 0, availability: 'Fully Booked' });
    expect(withBedTaken({ availableBeds: 0 })).toBeNull();
    expect(withBedReturned({ availableBeds: 0, availability: 'Fully Booked' })).toEqual({ availableBeds: 1, availability: 'Few spaces left' });
    expect(withBedReturned({ availableBeds: 1, availability: 'Fully Booked' })).toEqual({ availableBeds: 2, availability: 'Available' });
    expect(withBedReturned({ availableBeds: 1, availability: 'Available' })).toEqual({ availableBeds: 2 });
  });

  it('a move-in holds a bed; the last one makes it Full; a cancel gives it back; no bed, no accept', async () => {
    await w.listingStore.update(pid, { availableBeds: 1, availability: 'Available' });
    const a = (await w.market.request('student', move())).id;
    const b = (await w.market.request('student2', move())).id;
    await w.market.change('owner', a, { status: 'Accepted' });
    expect(await w.listingStore.get(pid)).toMatchObject({ availableBeds: 0, availability: 'Fully Booked' });
    expect(await w.marketStore.booking(a)).toMatchObject({ bedTaken: true });
    expect(await code(w.market.change('owner', b, { status: 'Accepted' }))).toBe('failed-precondition');
    await w.market.change('student', a, { status: 'Cancelled' });
    expect(await w.listingStore.get(pid)).toMatchObject({ availableBeds: 1, availability: 'Few spaces left' });
    expect(await w.marketStore.booking(a)).toMatchObject({ bedTaken: false });
    expect(await code(w.market.change('owner', b, { status: 'Accepted' }))).toBe('ok');
  });

  it('two accepts for the last bed: one wins; a visit takes no bed', async () => {
    await w.listingStore.update(pid, { availableBeds: 1 });
    const a = (await w.market.request('student', move())).id;
    const b = (await w.market.request('student2', move())).id;
    const r = await Promise.all([w.market.change('owner', a, { status: 'Accepted' }).catch((e) => e), w.market.change('owner', b, { status: 'Accepted' }).catch((e) => e)]);
    expect(r.filter((x) => x instanceof HttpsError).length).toBe(1);
    const v = (await w.market.request('student', { propertyId: pid, kind: 'visit', date: '2026-12-26', timeSlot: '10:00 AM' })).id;
    await w.market.change('owner', v, { status: 'Accepted' });
    expect((await w.listingStore.get(pid))!.availableBeds).toBe(0);
  });

  it('moving an accepted move-in gives the bed back until the owner answers again', async () => {
    await w.listingStore.update(pid, { availableBeds: 2 });
    const a = (await w.market.request('student', move())).id;
    await w.market.change('owner', a, { status: 'Accepted' });
    await w.market.change('student', a, { date: '2026-12-28' });
    expect((await w.listingStore.get(pid))!.availableBeds).toBe(2);
  });
});

describe('chat contact', () => {
  it('a request, not only a message, opens the way for the owner to write first', async () => {
    expect(await code(w.chat.contact('owner', 'owner', 'student'))).toBe('not-found');
    expect(await code(w.chat.send('owner', { propertyId: pid, receiverId: 'student', text: 'Hi' }))).toBe('permission-denied');
    await w.market.request('student', move());
    expect(await w.chat.contact('owner', 'owner', 'student')).toMatchObject({ landlordId: 'owner', studentId: 'student', studentName: 'Sara Ali', landlordName: 'Omar Hassan' });
    expect(await w.chat.contact('student', 'owner', 'student')).toMatchObject({ studentId: 'student' });
    expect(await code(w.chat.send('owner', { propertyId: pid, receiverId: 'student', text: 'Hi' }))).toBe('ok');
  });

  it('a message makes contact too; a stranger cannot look', async () => {
    await w.chat.send('student', { propertyId: pid, text: 'hello' });
    expect(await code(w.chat.contact('owner', 'owner', 'student'))).toBe('ok');
    expect(await code(w.chat.contact('student2', 'owner', 'student'))).toBe('permission-denied');
    expect(await code(w.chat.contact('owner', 'owner', 'student2'))).toBe('not-found');
  });
});

describe('chat unread', () => {
  it('lists what is waiting for the person without marking it read', async () => {
    const { threadId } = await w.chat.send('student', { propertyId: pid, text: 'one' });
    await w.chat.send('student', { propertyId: pid, text: 'two' });
    const first = await w.chat.unread('owner');
    expect(first.map((m) => m.text)).toEqual(['two', 'one']);
    expect(first[0]).toMatchObject({ propertyTitle: 'Sunny room', senderName: 'Sara Ali', receiverName: 'Omar Hassan' });
    expect((await w.chat.unread('owner')).length).toBe(2);
    expect((await w.chat.unread('student')).length).toBe(0);
    await w.chat.messages('owner', threadId);
    expect((await w.chat.unread('owner')).length).toBe(0);
    expect((await w.chat.threads('owner'))[0]).toMatchObject({ lastSenderId: 'student' });
  });
});

describe('chat safety', () => {
  it('sending the same message again stores and notifies once', async () => {
    const send = () => w.chat.send('student', { propertyId: pid, text: 'hello', clientId: 'abc12345' });
    const a = await send();
    w.notices.length = 0;
    const b = await send();
    expect(b).toEqual(a);
    expect(w.notices).toEqual([]);
    expect((await w.chat.messages('owner', a.threadId)).length).toBe(1);
    expect((await w.chat.threads('owner'))[0].unread).toBe(0);
  });

  it('messages carry both names and the place, also your own', async () => {
    const { threadId } = await w.chat.send('student', { propertyId: pid, text: 'hello' });
    expect((await w.chat.messages('student', threadId))[0]).toMatchObject({ senderName: 'Sara Ali', receiverName: 'Omar Hassan', propertyTitle: 'Sunny room' });
  });

  it('only the receiver reports, once; an administrator closes it', async () => {
    const { id } = await w.chat.send('student', { propertyId: pid, text: 'rude' });
    expect(await code(w.chat.report('student', id, { reason: 'abuse' }))).toBe('not-found');
    await w.chat.report('owner', id, { reason: 'abuse' });
    expect(await code(w.chat.report('owner', id, { reason: 'again' }))).toBe('already-exists');
    expect(await code(w.chat.reports('owner', false))).toBe('permission-denied');
    const [r] = await w.chat.reports('admin', false);
    expect(r).toMatchObject({ messageId: id, reporterId: 'owner', senderId: 'student', text: 'rude', status: 'open' });
    await w.chat.closeReport('admin', r.id, 'resolved');
    expect(await w.chat.reports('admin', false)).toEqual([]);
    expect((await w.chat.reports('admin', true))[0]).toMatchObject({ status: 'resolved' });
  });
});

describe('chat', () => {
  it('a student writes to the owner; both see the conversation; unread counts follow reading', async () => {
    const { threadId } = await w.chat.send('student', { propertyId: pid, text: '  Is it free in January?  ' });
    expect(threadId).toBe(`${pid}__student`);
    expect(w.notices.at(-1)).toMatchObject({ uid: 'owner', code: 'chat_message' });
    expect(await w.chat.threads('owner')).toEqual([expect.objectContaining({ id: threadId, withName: 'Sara Ali', unread: 1, lastMessage: 'Is it free in January?' })]);
    expect((await w.chat.threads('student'))[0]).toMatchObject({ withName: 'Omar Hassan', unread: 0 });
    w.clock.now += 1000;
    await w.chat.send('owner', { propertyId: pid, receiverId: 'student', text: 'Yes!' });
    expect((await w.chat.threads('student'))[0].unread).toBe(1);
    const read = await w.chat.messages('student', threadId);
    expect(read.map((m) => [m.senderId, m.text])).toEqual([['student', 'Is it free in January?'], ['owner', 'Yes!']]);
    expect((await w.chat.threads('student'))[0].unread).toBe(0);
    expect((await w.chat.threads('owner'))[0].unread).toBe(1);
    expect((await w.chat.messages('owner', threadId)).find((m) => m.senderId === 'student')!.read).toBe(true);
    expect((await w.chat.threads('owner'))[0].unread).toBe(0);
  });

  it('only the two sides and staff read; staff reading changes nothing', async () => {
    const { threadId } = await w.chat.send('student', { propertyId: pid, text: 'hello' });
    expect(await code(w.chat.messages('student2', threadId))).toBe('not-found');
    expect(await code(w.chat.messages('other', threadId))).toBe('not-found');
    expect(await code(w.chat.messages(undefined, threadId))).toBe('unauthenticated');
    expect((await w.chat.messages('admin', threadId)).length).toBe(1);
    expect((await w.chat.threads('owner'))[0].unread).toBe(1);
  });

  it('refuses: nobody signed in, an owner who was not written to first, another landlord, bad text, missing listing', async () => {
    expect(await code(w.chat.send(undefined, { propertyId: pid, text: 'x' }))).toBe('unauthenticated');
    expect(await code(w.chat.send('owner', { propertyId: pid, receiverId: 'student', text: 'hi' }))).toBe('permission-denied');
    expect(await code(w.chat.send('other', { propertyId: pid, text: 'hi' }))).toBe('permission-denied');
    expect(await code(w.chat.send('owner', { propertyId: pid, text: 'hi' }))).toBe('invalid-argument');
    for (const text of ['', '   ', 5, 'x'.repeat(2001)]) expect(await code(w.chat.send('student', { propertyId: pid, text }))).toBe('invalid-argument');
    expect(await code(w.chat.send('student', { propertyId: 'missing', text: 'x' }))).toBe('not-found');
    await w.listingStore.update(pid, { hidden: true });
    expect(await code(w.chat.send('student', { propertyId: pid, text: 'x' }))).toBe('not-found');
  });

  it('a student sends at most 20 a minute', async () => {
    for (let i = 0; i < MAX_MESSAGES_PER_MINUTE; i++) await w.chat.send('student', { propertyId: pid, text: `m${i}` });
    expect(await code(w.chat.send('student', { propertyId: pid, text: 'one more' }))).toBe('resource-exhausted');
    w.clock.now += 61_000;
    expect(await code(w.chat.send('student', { propertyId: pid, text: 'later' }))).toBe('ok');
  });

  it('an administrator removes a message; nobody else', async () => {
    const { id } = await w.chat.send('student', { propertyId: pid, text: 'rude' });
    expect(await code(w.chat.removeMessage('owner', id))).toBe('permission-denied');
    await w.chat.removeMessage('admin', id);
    expect(await code(w.chat.removeMessage('admin', id))).toBe('not-found');
  });
});

describe('blocking', () => {
  it('stops messages and requests both ways, ends waiting requests, and unblocking restores them', async () => {
    await w.chat.send('student', { propertyId: pid, text: 'hi' });
    const waiting = (await w.market.request('student', move())).id;
    expect(await w.chat.block('owner', 'student')).toMatchObject({ blocked: true, requestsEnded: 1 });
    expect(await w.marketStore.booking(waiting)).toMatchObject({ status: 'Cancelled', updatedBy: 'system' });
    expect(await code(w.chat.send('student', { propertyId: pid, text: 'hello?' }))).toBe('permission-denied');
    expect(await code(w.chat.send('owner', { propertyId: pid, receiverId: 'student', text: 'no' }))).toBe('permission-denied');
    expect(await code(w.market.request('student', move({ date: '2026-12-26' })))).toBe('permission-denied');
    expect(await w.chat.blocks('owner')).toEqual([{ userId: 'student', name: 'Sara Ali', at: expect.any(Number) }]);
    expect(await w.chat.blocks('student')).toEqual([]);
    await w.chat.unblock('owner', 'student');
    expect(await code(w.chat.send('student', { propertyId: pid, text: 'hello again' }))).toBe('ok');
  });

  it('after a block, an accepted request can only be ended, not moved', async () => {
    const id = (await w.market.request('student', move())).id;
    await w.market.change('owner', id, { status: 'Accepted' });
    await w.chat.block('owner', 'student');
    expect(await code(w.market.change('student', id, { date: '2026-12-28' }))).toBe('permission-denied');
    expect(await code(w.market.change('student', id, { status: 'Cancelled' }))).toBe('ok');
  });

  it('cannot block yourself, nobody, or support', async () => {
    expect(await code(w.chat.block('owner', 'owner'))).toBe('invalid-argument');
    expect(await code(w.chat.block('owner', 'nobody'))).toBe('not-found');
    expect(await code(w.chat.block('owner', 'admin'))).toBe('permission-denied');
    expect(await code(w.chat.block(undefined, 'student'))).toBe('unauthenticated');
  });
});

describe('support tickets', () => {
  const ask = (over: any = {}) => ({ subject: 'Cannot pay', category: 'account', text: 'The receipt upload fails.', ...over });

  it('a user opens a ticket; support answers; the user reads it and answers back; either closes it', async () => {
    const { id } = await w.support.open('student', ask());
    expect((await w.support.mine('student'))[0]).toMatchObject({ id, status: 'open', userName: 'Sara Ali', role: 'student', unread: false });
    expect((await w.support.all('admin', 'open')).length).toBe(1);
    w.clock.now += 1000;
    await w.support.reply('admin', id, { text: 'Try again now.' });
    expect(w.notices.at(-1)).toMatchObject({ uid: 'student', code: 'support_reply' });
    expect((await w.support.mine('student'))[0]).toMatchObject({ status: 'answered', unread: true, fromSupport: true, lastMessage: 'Try again now.' });
    const view = await w.support.get('student', id);
    expect(view.messages.map((m) => [m.fromSupport, m.text])).toEqual([[false, 'The receipt upload fails.'], [true, 'Try again now.']]);
    expect(view.ticket.unread).toBe(false);
    await w.support.reply('student', id, { text: 'Works, thanks.' });
    expect((await w.support.get('admin', id)).ticket).toMatchObject({ status: 'open', fromSupport: false });
    await w.support.setStatus('student', id, 'closed');
    expect((await w.support.get('student', id)).ticket.status).toBe('closed');
    await w.support.reply('student', id, { text: 'Still broken' });
    expect((await w.support.get('student', id)).ticket.status).toBe('open');
  });

  it('only the owner and staff see a ticket; only support marks it answered; input is checked', async () => {
    const { id } = await w.support.open('student', ask());
    expect(await code(w.support.get('student2', id))).toBe('not-found');
    expect(await code(w.support.reply('student2', id, { text: 'x' }))).toBe('not-found');
    expect(await code(w.support.setStatus('student2', id, 'closed'))).toBe('not-found');
    expect(await code(w.support.setStatus('student', id, 'answered'))).toBe('permission-denied');
    expect(await code(w.support.setStatus('admin', id, 'answered'))).toBe('ok');
    expect(await code(w.support.setStatus('student', id, 'weird'))).toBe('invalid-argument');
    expect(await code(w.support.all('student'))).toBe('permission-denied');
    expect(await code(w.support.all('admin', 'weird'))).toBe('invalid-argument');
    for (const bad of [ask({ subject: ' ' }), ask({ subject: 'x'.repeat(121) }), ask({ category: 'nope' }), ask({ text: '' }), null]) {
      expect(await code(w.support.open('student', bad))).toBe('invalid-argument');
    }
    expect(await code(w.support.open('admin', ask()))).toBe('permission-denied');
    expect(await code(w.support.open(undefined, ask()))).toBe('unauthenticated');
  });

  it('a suspended person can still ask; ten open tickets is the most', async () => {
    w.db.users.get('student')!.suspended = true;
    for (let i = 0; i < 10; i++) w.clock.now += DAY / 100, await w.support.open('student', ask());
    expect(await code(w.support.open('student', ask()))).toBe('resource-exhausted');
    const first = (await w.support.mine('student')).at(-1)!;
    await w.support.setStatus('student', first.id, 'closed');
    expect(await code(w.support.open('student', ask()))).toBe('ok');
  });
});
