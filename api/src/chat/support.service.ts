import { Inject, Injectable } from '@nestjs/common';
import { CLOCK, NOTIFIER, Notifier } from '../billing/store';
import { HttpsError } from '../common/errors';
import { IDENTITY, IdentityStore } from '../identity/store';
import { cleanText } from './chat.service';
import { CHAT_STORE, ChatStore } from './store';

const denied = (m = 'Not allowed.') => new HttpsError('permission-denied', m);
export const CATEGORIES = ['chat', 'account', 'booking', 'listing', 'other'];
export const STATUSES = ['open', 'answered', 'closed'];
export const MAX_OPEN_TICKETS = 10;

@Injectable()
export class SupportService {
  constructor(
    @Inject(CHAT_STORE) private readonly store: ChatStore,
    @Inject(IDENTITY) private readonly identity: IdentityStore,
    @Inject(CLOCK) private readonly now: () => number,
    @Inject(NOTIFIER) private readonly notifier: Notifier,
  ) {}

  /** Suspended people may write here too: they are the ones who need to ask. */
  private async person(uid?: string) {
    if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.');
    const u = await this.identity.user(uid);
    if (!u) throw new HttpsError('unauthenticated', 'Sign in first.');
    return { user: u, staff: await this.identity.isAdmin(uid) };
  }

  async open(uid: string | undefined, data: any) {
    const { user, staff } = await this.person(uid);
    if (staff || !['student', 'landlord'].includes(user.role)) throw denied('Support staff do not open tickets.');
    const subject = cleanText(data?.subject, 120, 'Subject');
    const text = cleanText(data?.text, 2000, 'Message');
    if (!CATEGORIES.includes(data?.category)) throw new HttpsError('invalid-argument', `Category is one of: ${CATEGORIES.join(', ')}.`);
    const t = this.now();
    const id = await this.store.tx(`user:${uid}`, async (tx) => {
      const open = (await this.store.ticketsOf(uid!, 200)).filter((x) => x.status !== 'closed').length;
      if (open >= MAX_OPEN_TICKETS) throw new HttpsError('resource-exhausted', `You can have ${MAX_OPEN_TICKETS} open tickets at most.`);
      const tid = await tx.insertTicket({
        userId: uid, userName: user.name, role: user.role, subject, category: data.category, status: 'open',
        createdAt: t, updatedAt: t, lastMessage: text.slice(0, 200), fromSupport: false, unread: false,
      });
      await tx.insertTicketMessage({ ticketId: tid, senderId: uid, fromSupport: false, text, createdAt: t });
      return tid;
    });
    return { id };
  }

  async mine(uid: string | undefined) {
    await this.person(uid);
    return this.store.ticketsOf(uid!, 200);
  }

  /** Staff see every ticket (one status if asked), the ones waiting for an answer first by age. */
  async all(uid: string | undefined, status?: string) {
    const { staff } = await this.person(uid);
    if (!staff) throw denied('Only administrators can do this.');
    if (status !== undefined && !STATUSES.includes(status)) throw new HttpsError('invalid-argument', 'Unknown status.');
    return this.store.allTickets(status, 500);
  }

  async get(uid: string | undefined, id: string) {
    const { staff } = await this.person(uid);
    const ticket = await this.store.ticket(id);
    if (!ticket || (ticket.userId !== uid && !staff)) throw new HttpsError('not-found', 'No such ticket.');
    // Opening it is reading the answer.
    if (ticket.userId === uid && ticket.unread) {
      await this.store.tx(`ticket:${id}`, (tx) => tx.patchTicket(id, { unread: false }));
      ticket.unread = false;
    }
    return { ticket, messages: await this.store.ticketMessages(id, 500) };
  }

  /** The owner writes again (a closed ticket opens again); staff answer (the ticket becomes "answered" and unread for the owner). */
  async reply(uid: string | undefined, id: string, data: any) {
    const { staff } = await this.person(uid);
    const text = cleanText(data?.text, 2000, 'Message');
    const t = this.now();
    const ticket = await this.store.tx(`ticket:${id}`, async (tx) => {
      const k = await tx.ticket(id);
      if (!k || (k.userId !== uid && !staff)) throw new HttpsError('not-found', 'No such ticket.');
      const fromSupport = k.userId !== uid;
      await tx.insertTicketMessage({ ticketId: id, senderId: uid, fromSupport, text, createdAt: t });
      await tx.patchTicket(id, fromSupport
        ? { status: 'answered', fromSupport: true, unread: true, updatedAt: t, lastMessage: text.slice(0, 200) }
        : { status: 'open', fromSupport: false, updatedAt: t, lastMessage: text.slice(0, 200) });
      return k;
    });
    if (ticket.userId !== uid) {
      await this.notifier.tell({ uid: ticket.userId, eventId: `support-${id}-${t}`, code: 'support_reply', args: { subject: ticket.subject } });
    }
    return { id };
  }

  /** The owner opens or closes it; staff may set any status. */
  async setStatus(uid: string | undefined, id: string, status: unknown) {
    const { staff } = await this.person(uid);
    if (typeof status !== 'string' || !STATUSES.includes(status)) throw new HttpsError('invalid-argument', `Status is one of: ${STATUSES.join(', ')}.`);
    await this.store.tx(`ticket:${id}`, async (tx) => {
      const k = await tx.ticket(id);
      if (!k || (k.userId !== uid && !staff)) throw new HttpsError('not-found', 'No such ticket.');
      if (!staff && status === 'answered') throw denied('Only support can mark a ticket answered.');
      await tx.patchTicket(id, { status, updatedAt: this.now() });
    });
    return { id, status };
  }
}
