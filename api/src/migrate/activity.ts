import { Doc } from '../billing/store';
import { IdentityStore } from '../identity/store';
import { ListingStore } from '../listings/store';
import { ActivityTarget } from './target';

// The copy of requests, stays, reviews, saved places, chat, support and blocks (Stages 2.2 and 2.3 of docs/plans/DEPLOY.md).
// Run after the people and listings are copied: chat needs to know who is the student. It only READS Firestore, and every
// write is an upsert by Firestore's id, so it is safe to run again BEFORE an area is switched on (afterwards it would
// overwrite what was written through the API).

export type Rows = AsyncIterable<[string, Record<string, any>]>;

export interface ActivitySource {
  users(): Rows;
  bookings(): Rows;
  stays(): Rows;
  reviews(): Rows;
  messages(): Rows;
  tickets(): Rows;
  ticketMessages(ticketId: string): Rows;
  /** `[blockerId, blockedId, doc]`. */
  blocks(): AsyncIterable<[string, string, Record<string, any>]>;
}

export interface Tally { read: number; written: number; skipped: { id: string; reason: string }[] }
export type ActivityReport = Record<'bookings' | 'stays' | 'reviews' | 'favourites' | 'messages' | 'threads' | 'tickets' | 'ticketMessages' | 'blocks', Tally> & { dryRun: boolean };

const STATUSES = ['Pending', 'Accepted', 'Rejected', 'Cancelled'];
const text = (v: unknown) => (typeof v === 'string' ? v : '');
const num = (v: unknown) => (typeof v === 'number' && Number.isFinite(v) ? Math.trunc(v) : 0);

export async function copyActivity(
  source: ActivitySource,
  to: { identity: IdentityStore; listings: ListingStore; activity: ActivityTarget },
  opts: { dryRun?: boolean } = {},
): Promise<ActivityReport> {
  const dryRun = opts.dryRun === true;
  const tally = (): Tally => ({ read: 0, written: 0, skipped: [] });
  const r: ActivityReport = {
    dryRun, bookings: tally(), stays: tally(), reviews: tally(), favourites: tally(), messages: tally(), threads: tally(),
    tickets: tally(), ticketMessages: tally(), blocks: tally(),
  };
  const write = async (t: Tally, fn: () => Promise<unknown>) => { if (!dryRun) await fn(); t.written++; };
  const skip = (t: Tally, id: string, reason: string) => { t.skipped.push({ id, reason }); };

  const users = new Map<string, Record<string, any>>();
  for await (const [id, d] of source.users()) {
    users.set(id, d);
    const saved: unknown[] = Array.isArray(d.favorites) ? d.favorites : [];
    for (let i = 0; i < saved.length; i++) {
      const propertyId = saved[i];
      if (typeof propertyId !== 'string' || !propertyId) continue;
      r.favourites.read++;
      // The list is kept in the order saved; a larger number is a later save.
      await write(r.favourites, () => to.activity.putFavourite(id, propertyId, i + 1));
    }
  }

  // Which accepted booking gave a stay, so that cancelling it later takes the stay back.
  const accepted = new Map<string, { id: string; date: string }>();
  for await (const [id, d] of source.bookings()) {
    r.bookings.read++;
    if (!text(d.studentId) || !text(d.landlordId) || !text(d.propertyId)) { skip(r.bookings, id, 'missing people or place'); continue; }
    if (!STATUSES.includes(d.status)) { skip(r.bookings, id, `status "${String(d.status)}"`); continue; }
    if (d.status === 'Accepted') {
      const key = `${d.propertyId}__${d.studentId}`;
      const had = accepted.get(key);
      if (!had || text(d.date) < had.date) accepted.set(key, { id, date: text(d.date) });
    }
    await write(r.bookings, () => to.activity.putBooking(id, { ...d, createdAt: num(d.createdAt) }));
  }

  for await (const [id, d] of source.stays()) {
    r.stays.read++;
    if (!Number.isInteger(d.fromDay)) { skip(r.stays, id, 'no start day'); continue; }
    const booking = accepted.get(id);
    await write(r.stays, () => to.activity.putStay(id, booking ? { ...d, bookingId: booking.id } : d));
  }

  for await (const [id, d] of source.reviews()) {
    r.reviews.read++;
    if (!text(d.propertyId) || !text(d.userId) || id !== `${d.propertyId}__${d.userId}`) { skip(r.reviews, id, 'not one per person and place'); continue; }
    await write(r.reviews, () => to.activity.putReview(id, { ...d, createdAt: num(d.createdAt) }));
  }

  // Messages, and from them one conversation per listing and student.
  const threads = new Map<string, { doc: Doc; newest: number }>();
  const owners = new Map<string, string | null>();
  const ownerOf = async (propertyId: string) => {
    if (!owners.has(propertyId)) owners.set(propertyId, (await to.listings.get(propertyId))?.landlordId ?? null);
    return owners.get(propertyId)!;
  };
  const name = async (uid: string) => text(users.get(uid)?.name) || (await to.identity.user(uid))?.name || '';
  for await (const [id, d] of source.messages()) {
    r.messages.read++;
    const from = text(d.senderId);
    const receiver = text(d.receiverId);
    const propertyId = text(d.propertyId);
    if (!from || !receiver || !propertyId) { skip(r.messages, id, 'missing people or place'); continue; }
    // The student is whoever does not own the listing; if it is gone, whoever's account is a student's.
    const owner = await ownerOf(propertyId);
    const studentId = owner === from ? receiver : owner === receiver ? from
      : users.get(from)?.role === 'student' ? from : users.get(receiver)?.role === 'student' ? receiver : null;
    if (!studentId) { skip(r.messages, id, 'cannot tell who the student is'); continue; }
    const landlordId = studentId === from ? receiver : from;
    const threadId = `${propertyId}__${studentId}`;
    const createdAt = num(d.createdAt);
    const read = d.read === true;
    await write(r.messages, () => to.activity.putMessage(id, { threadId, propertyId, senderId: from, receiverId: receiver, text: text(d.text), createdAt, read }));

    let t = threads.get(threadId);
    if (!t) {
      t = { newest: -1, doc: { propertyId, studentId, landlordId, propertyTitle: text(d.propertyTitle), unreadStudent: 0, unreadLandlord: 0 } };
      threads.set(threadId, t);
    }
    if (!read) t.doc[receiver === studentId ? 'unreadStudent' : 'unreadLandlord'] += 1;
    if (createdAt > t.newest) {
      t.newest = createdAt;
      Object.assign(t.doc, { lastAt: createdAt, lastMessage: text(d.text).slice(0, 200), lastSenderId: from });
    }
  }
  for (const [id, { doc }] of threads) {
    r.threads.read++;
    const named = { ...doc, studentName: await name(doc.studentId), landlordName: await name(doc.landlordId) };
    await write(r.threads, () => to.activity.putThread(id, named));
  }

  for await (const [id, d] of source.tickets()) {
    r.tickets.read++;
    if (!text(d.userId)) { skip(r.tickets, id, 'no owner'); continue; }
    await write(r.tickets, () => to.activity.putTicket(id, { ...d, status: text(d.status) || 'open', createdAt: num(d.createdAt), updatedAt: num(d.updatedAt) }));
    for await (const [mid, m] of source.ticketMessages(id)) {
      r.ticketMessages.read++;
      await write(r.ticketMessages, () => to.activity.putTicketMessage(mid, { ...m, ticketId: id, createdAt: num(m.createdAt) }));
    }
  }

  for await (const [blocker, blocked, d] of source.blocks()) {
    r.blocks.read++;
    await write(r.blocks, () => to.activity.putBlock(blocker, blocked, text(d.name), num(d.createdAt)));
  }
  return r;
}
