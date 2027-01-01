import { Inject, Injectable } from '@nestjs/common';
import { CLOCK } from '../billing/store';
import { CHAT_STORE, ChatStore } from '../chat/store';
import { HttpsError } from '../common/errors';
import { IDENTITY, IdentityStore } from '../identity/store';
import { LISTING_STORE, ListingStore } from '../listings/store';
import { MARKET_STORE, MarketStore } from '../market/store';

const denied = (m = 'Only administrators can do this.') => new HttpsError('permission-denied', m);

@Injectable()
export class AdminService {
  constructor(
    @Inject(IDENTITY) private readonly identity: IdentityStore,
    @Inject(LISTING_STORE) private readonly listings: ListingStore,
    @Inject(MARKET_STORE) private readonly market: MarketStore,
    @Inject(CHAT_STORE) private readonly chat: ChatStore,
    @Inject(CLOCK) private readonly now: () => number,
  ) {}

  private async admin(uid?: string) {
    if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.');
    if (!(await this.identity.isAdmin(uid))) throw denied();
  }

  /** A person reports a listing: one report per person and listing; not your own listing. */
  async report(uid: string | undefined, propertyId: string, reason: unknown) {
    if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.');
    const me = await this.identity.user(uid);
    if (!me || me.suspended) throw denied('This account cannot report.');
    if (typeof reason !== 'string' || reason.trim().length < 1 || reason.length > 200) throw new HttpsError('invalid-argument', 'Reason is 1 to 200 characters.');
    const l = await this.listings.get(propertyId);
    if (!l) throw new HttpsError('not-found', 'No such listing.');
    if (l.landlordId === uid) throw new HttpsError('failed-precondition', 'This is your own listing.');
    const id = `${propertyId}__${uid}`;
    const made = await this.market.insertReport(id, {
      propertyId, propertyTitle: l.title, landlordId: l.landlordId, reporterId: uid, reason: reason.trim(), status: 'open', createdAt: this.now(),
    });
    if (!made) throw new HttpsError('already-exists', 'You already reported this listing.');
    return { id };
  }

  async reports(uid: string | undefined, status?: string) {
    await this.admin(uid);
    if (status !== undefined && !['open', 'resolved', 'dismissed'].includes(status)) throw new HttpsError('invalid-argument', 'Unknown status.');
    return this.market.reports(status, 500);
  }

  async resolveReport(uid: string | undefined, id: string, status: unknown) {
    await this.admin(uid);
    if (status !== 'resolved' && status !== 'dismissed') throw new HttpsError('invalid-argument', 'Status is resolved or dismissed.');
    if (!(await this.market.patchReport(id, { status, resolvedBy: uid, resolvedAt: this.now() }))) throw new HttpsError('not-found', 'No such report.');
    return { id, status };
  }

  async deleteBooking(uid: string | undefined, id: string) {
    await this.admin(uid);
    const deleted = await this.market.tx(`booking:${id}`, async (tx) => {
      if (!(await tx.booking(id))) return false;
      await tx.deleteBooking(id);
      return true;
    });
    if (!deleted) throw new HttpsError('not-found', 'No such request.');
    return { id, status: 'deleted' };
  }

  async users(uid: string | undefined, q = '', limit = 50) {
    await this.admin(uid);
    const n = Math.min(Math.max(Math.trunc(limit) || 50, 1), 200);
    return (await this.identity.searchUsers(q.slice(0, 100), n)).map(({ passwordHash: _hidden, ...u }) => u);
  }

  async user(uid: string | undefined, id: string) {
    await this.admin(uid);
    const record = await this.identity.user(id);
    if (!record) throw new HttpsError('not-found', 'No such person.');
    const { passwordHash: _hidden, ...user } = record;
    return user;
  }

  async setSuspended(uid: string | undefined, id: string, suspended: unknown, reason?: unknown) {
    await this.admin(uid);
    if (typeof suspended !== 'boolean') throw new HttpsError('invalid-argument', 'Say true or false.');
    if (id === uid) throw new HttpsError('failed-precondition', 'You cannot suspend yourself.');
    if (await this.identity.isAdmin(id)) throw denied('Administrators cannot be suspended here.');
    const cleanReason = typeof reason === 'string' ? reason.trim() : '';
    if (suspended && (cleanReason.length < 1 || cleanReason.length > 500)) {
      throw new HttpsError('invalid-argument', 'A suspension reason is 1 to 500 characters.');
    }
    if (!(await this.identity.setSuspended(id, suspended, suspended
      ? { reason: cleanReason, adminId: uid!, at: this.now() }
      : undefined))) throw new HttpsError('not-found', 'No such person.');
    return { id, suspended, reason: suspended ? cleanReason : '' };
  }

  /** The numbers for the dashboard's front page. */
  async stats(uid: string | undefined) {
    await this.admin(uid);
    const [users, listings, bookings, openReports, openTickets, waitingTickets] = await Promise.all([
      this.identity.userCounts(), this.listings.counts(), this.market.bookingCounts(), this.market.reports('open', 1000),
      this.chat.allTickets('open', 1000), this.chat.allTickets('answered', 1000),
    ]);
    return { users, listings, bookings, openReports: openReports.length, openTickets: openTickets.length, answeredTickets: waitingTickets.length };
  }
}
