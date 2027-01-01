import { Inject, Injectable } from '@nestjs/common';
import { CLOCK, Doc, NOTIFIER, Notifier } from '../billing/store';
import { HttpsError } from '../common/errors';
import { IDENTITY, IdentityStore } from '../identity/store';
import { isLive } from '../listings/rules';
import { LISTING_STORE, ListingStore } from '../listings/store';
import { MarketService } from '../market/market.service';
import { CHAT_STORE, ChatStore, ReportKind } from './store';
import { VerificationService } from '../verification/verification.service';

const denied = (m = 'Not allowed.') => new HttpsError('permission-denied', m);
const unauth = () => new HttpsError('unauthenticated', 'Sign in first.');
const bad = (m: string) => new HttpsError('invalid-argument', m);
export const MAX_MESSAGES_PER_MINUTE = 20;
const MAX_LIST = 500;

export const cleanText = (v: unknown, max: number, what = 'Message') => {
  if (typeof v !== 'string') throw bad(`${what} must be text.`);
  const t = v.trim();
  if (t.length < 1 || t.length > max) throw bad(`${what} is 1 to ${max} characters.`);
  return t;
};

@Injectable()
export class ChatService {
  constructor(
    @Inject(CHAT_STORE) private readonly store: ChatStore,
    @Inject(LISTING_STORE) private readonly listings: ListingStore,
    @Inject(IDENTITY) private readonly identity: IdentityStore,
    @Inject(CLOCK) private readonly now: () => number,
    @Inject(NOTIFIER) private readonly notifier: Notifier,
    private readonly market: MarketService,
    private readonly verification: VerificationService,
  ) {}

  private async active(uid?: string) {
    if (!uid) throw unauth();
    const u = await this.identity.user(uid);
    if (!u) throw unauth();
    if (u.suspended) throw denied('This account is suspended.');
    return u;
  }

  /**
   * A student writes to a listing's owner (and so starts the conversation); the owner answers a student who wrote first
   * (`receiverId`). One conversation per listing and student: `propertyId__studentId`.
   */
  async send(uid: string | undefined, data: any) {
    const me = await this.active(uid);
    await this.verification.requireApprovedIfEnforced(uid);
    if (typeof data?.propertyId !== 'string' || !data.propertyId) throw bad('Choose a place.');
    const text = cleanText(data.text, 2000);
    // The app's own id for this message: sending it again (a reply that got lost) must not store it twice.
    const clientId = typeof data.clientId === 'string' && /^[A-Za-z0-9_-]{8,64}$/.test(data.clientId) ? (data.clientId as string) : undefined;
    const listing = await this.listings.get(data.propertyId);
    if (!listing) throw new HttpsError('not-found', 'No such listing.');
    const t = this.now();
    let studentId: string;
    let receiverId: string;
    if (listing.landlordId === uid) {
      if (typeof data.receiverId !== 'string' || !data.receiverId || data.receiverId === uid) throw bad('Say who you are answering.');
      studentId = data.receiverId;
      receiverId = studentId;
    } else if (me.role === 'student') {
      if (!isLive(listing)) throw new HttpsError('not-found', 'That place is not available.');
      studentId = uid!;
      receiverId = listing.landlordId;
    } else {
      throw denied('Only students and the listing\'s owner can write here.');
    }
    if (await this.store.blockedBetween(uid!, receiverId)) throw denied('You cannot write to this person.');
    const other = await this.identity.user(receiverId);
    if (!other || other.suspended) throw new HttpsError('not-found', 'That person cannot be reached.');
    if ((await this.store.sentSince(uid!, t - 60_000)) >= MAX_MESSAGES_PER_MINUTE) throw new HttpsError('resource-exhausted', 'Slow down a little.');

    const threadId = `${listing.id}__${studentId}`;
    const { id, repeated } = await this.store.tx(`thread:${threadId}`, async (tx) => {
      const sent = clientId ? (await this.store.messagesOf(threadId, MAX_LIST)).find((m) => m.senderId === uid && m.clientId === clientId) : undefined;
      if (sent) return { id: sent.id as string, repeated: true };
      const existing = await tx.thread(threadId);
      if (!existing && uid !== studentId && (await this.market.firstRequestBetween(studentId, uid!)) === null) throw denied('The student has to write first.');
      const student = studentId === uid ? me : other;
      const landlord = studentId === uid ? other : me;
      const toLandlord = uid === studentId;
      const thread: Doc = {
        propertyId: listing.id, propertyTitle: listing.title, studentId, landlordId: listing.landlordId,
        studentName: student.name, landlordName: landlord.name,
        unreadStudent: existing?.unreadStudent ?? 0, unreadLandlord: existing?.unreadLandlord ?? 0,
        ...(existing ?? {}),
        lastMessage: text.slice(0, 200), lastAt: t, lastSenderId: uid,
      };
      thread[toLandlord ? 'unreadLandlord' : 'unreadStudent'] += 1;
      await tx.putThread(threadId, thread);
      const mid = await tx.insertMessage({ threadId, propertyId: listing.id, senderId: uid, receiverId, text, createdAt: t, read: false, ...(clientId ? { clientId } : {}) });
      return { id: mid, repeated: false };
    });
    if (!repeated) await this.notifier.tell({ uid: receiverId, eventId: `chat-${id}`, code: 'chat_message', args: { from: me.name, property: listing.title } });
    return { id, threadId };
  }

  /**
   * Whether the student has been in touch with the landlord (a message or a request), with both names as stored.
   * Only the two of them can ask. Null when there is none.
   */
  async contact(uid: string | undefined, landlordId: string, studentId: string) {
    await this.active(uid);
    if (uid !== landlordId && uid !== studentId) throw denied();
    const times: number[] = [];
    for (const t of await this.store.threadsOf(studentId, MAX_LIST)) if (t.landlordId === landlordId && t.studentId === studentId) times.push(Number(t.lastAt) || 0);
    const asked = await this.market.firstRequestBetween(studentId, landlordId);
    if (asked !== null) times.push(asked);
    if (!times.length) throw new HttpsError('not-found', 'No contact yet.');
    const [student, landlord] = [await this.identity.user(studentId), await this.identity.user(landlordId)];
    return { landlordId, studentId, landlordName: landlord?.name ?? '', studentName: student?.name ?? '', createdAt: Math.min(...times) };
  }

  /** The conversations the person is in, newest first, with how many messages are unread for them. */
  async threads(uid: string | undefined) {
    await this.active(uid);
    return (await this.store.threadsOf(uid!, MAX_LIST)).map((t) => ({
      id: t.id, propertyId: t.propertyId, propertyTitle: t.propertyTitle,
      withId: t.studentId === uid ? t.landlordId : t.studentId, withName: t.studentId === uid ? t.landlordName : t.studentName,
      lastMessage: t.lastMessage, lastAt: t.lastAt, lastSenderId: t.lastSenderId ?? '', unread: t.studentId === uid ? t.unreadStudent : t.unreadLandlord,
    }));
  }

  /** Messages written to the person that they have not read yet, newest first. Reading this does not mark them read. */
  async unread(uid: string | undefined, limit = 100) {
    await this.active(uid);
    const out: Doc[] = [];
    for (const t of await this.store.threadsOf(uid!, MAX_LIST)) {
      if (!((t.studentId === uid ? t.unreadStudent : t.unreadLandlord) > 0)) continue;
      for (const m of await this.store.messagesOf(t.id, MAX_LIST)) {
        if (m.receiverId !== uid || m.read !== false) continue;
        const mine = t.studentId === uid;
        out.push({ ...m, propertyTitle: t.propertyTitle, senderName: mine ? t.landlordName : t.studentName, receiverName: mine ? t.studentName : t.landlordName });
      }
    }
    return out.sort((a, b) => b.createdAt - a.createdAt || String(b.id).localeCompare(String(a.id), undefined, { numeric: true })).slice(0, Math.max(1, Math.min(limit, MAX_LIST)));
  }

  /** The messages of a conversation, oldest first. Reading them marks them read for the reader (not for an administrator). */
  async messages(uid: string | undefined, threadId: string, after?: number) {
    await this.active(uid);
    const thread = await this.store.thread(threadId);
    const staff = !!thread && thread.studentId !== uid && thread.landlordId !== uid && (await this.identity.isAdmin(uid!));
    if (!thread || (!staff && thread.studentId !== uid && thread.landlordId !== uid)) throw new HttpsError('not-found', 'No such conversation.');
    if (!staff) {
      await this.store.tx(`thread:${threadId}`, async (tx) => {
        const n = await tx.markRead(threadId, uid!);
        const fresh = await tx.thread(threadId);
        if (n > 0 && fresh) await tx.putThread(threadId, { ...fresh, [fresh.studentId === uid ? 'unreadStudent' : 'unreadLandlord']: 0 });
      });
    }
    return (await this.store.messagesOf(threadId, MAX_LIST, after)).map((m) => this.named(m, thread));
  }

  private named(m: Doc, t: Doc): Doc {
    const name = (id: string) => (id === t.studentId ? t.studentName : t.landlordName);
    return { ...m, propertyTitle: t.propertyTitle, senderName: name(m.senderId), receiverName: name(m.receiverId) };
  }

  // ---- reports about messages ----

  /** The person a message was written to reports it, once. The text is copied, so it stays if the message goes. */
  async report(uid: string | undefined, messageId: string, data: any) {
    await this.active(uid);
    const reason = cleanText(data?.reason, 200, 'Reason');
    const m = await this.store.message(messageId);
    if (!m || m.receiverId !== uid) throw new HttpsError('not-found', 'No such message.');
    const id = `${messageId}__${uid}`;
    const fresh = await this.store.addReport(id, { kind: 'message', messageId, reporterId: uid, senderId: m.senderId, text: m.text, reason, status: 'open', createdAt: this.now() });
    if (!fresh) throw new HttpsError('already-exists', 'You already reported this message.');
    return { id };
  }

  /** Anyone but its author reports a review, once. The comment is copied. */
  async reportReview(uid: string | undefined, reviewId: string, data: any) {
    await this.active(uid);
    const reason = cleanText(data?.reason, 200, 'Reason');
    const rv = await this.market.findReview(reviewId);
    if (!rv || rv.userId === uid) throw new HttpsError('not-found', 'No such review.');
    return this.file(`${reviewId}__${uid}`, { kind: 'review', reviewId, propertyId: rv.propertyId, authorId: rv.userId, reporterId: uid, text: rv.comment ?? '', reason });
  }

  /** One of the two people of a request reports it, once. */
  async reportBooking(uid: string | undefined, bookingId: string, data: any) {
    await this.active(uid);
    const reason = cleanText(data?.reason, 200, 'Reason');
    const b = await this.market.findBooking(bookingId);
    if (!b || (b.studentId !== uid && b.landlordId !== uid)) throw new HttpsError('not-found', 'No such request.');
    return this.file(`${bookingId}__${uid}`, {
      kind: 'booking', bookingId, propertyId: b.propertyId, propertyTitle: b.propertyTitle ?? '', studentId: b.studentId,
      landlordId: b.landlordId, reporterId: uid, text: b.notes ?? '', reason,
    });
  }

  private async file(id: string, doc: Doc) {
    if (!(await this.store.addReport(id, { ...doc, status: 'open', createdAt: this.now() }))) throw new HttpsError('already-exists', 'You already reported this.');
    return { id };
  }

  async reports(uid: string | undefined, closed: boolean, limit = 100, kind: ReportKind = 'message') {
    await this.active(uid);
    if (!(await this.identity.isAdmin(uid!))) throw denied('Only administrators can do this.');
    return this.store.reports(kind, closed ? ['resolved', 'dismissed'] : ['open'], Math.max(1, Math.min(limit, MAX_LIST)));
  }

  async closeReport(uid: string | undefined, id: string, status: unknown) {
    await this.active(uid);
    if (!(await this.identity.isAdmin(uid!))) throw denied('Only administrators can do this.');
    if (status !== 'resolved' && status !== 'dismissed') throw bad('Status is resolved or dismissed.');
    if (!(await this.store.setReportStatus(id, status))) throw new HttpsError('not-found', 'No such report.');
    return { id, status };
  }

  /** An administrator removes an abusive message. */
  async removeMessage(uid: string | undefined, id: string) {
    await this.active(uid);
    if (!(await this.identity.isAdmin(uid!))) throw denied('Only administrators can do this.');
    if (!(await this.store.removeMessage(id))) throw new HttpsError('not-found', 'No such message.');
    return { status: 'deleted' };
  }

  // ---- blocking ----

  /** Blocks someone: neither can write to the other or send a request, and waiting requests between them end. */
  async block(uid: string | undefined, otherId: string) {
    const me = await this.active(uid);
    if (otherId === uid) throw bad('You cannot block yourself.');
    const other = await this.identity.user(otherId);
    if (!other) throw new HttpsError('not-found', 'No such person.');
    if (other.role === 'admin') throw denied('You cannot block support.');
    await this.store.addBlock(uid!, otherId, other.name, this.now());
    const ended = await this.market.endPendingBetween(uid!, otherId);
    return { blocked: true, requestsEnded: ended, by: me.id };
  }

  async unblock(uid: string | undefined, otherId: string) {
    await this.active(uid);
    await this.store.removeBlock(uid!, otherId);
    return { blocked: false };
  }

  async blocks(uid: string | undefined) {
    await this.active(uid);
    return (await this.store.blocksOf(uid!)).map((b) => ({ userId: b.other, name: b.name, at: b.at }));
  }
}
