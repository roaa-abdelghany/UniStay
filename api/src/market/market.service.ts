import { Inject, Injectable } from '@nestjs/common';
import { CLOCK, Doc, NOTIFIER, Notifier } from '../billing/store';
import { HttpsError } from '../common/errors';
import { IDENTITY, IdentityStore } from '../identity/store';
import { isLive, publicView } from '../listings/rules';
import { LISTING_STORE, ListingStore } from '../listings/store';
import { CHAT_STORE, ChatStore } from '../chat/store';
import { MAX_ACTIVE_PER_STUDENT, applyChange, isUniversityEmail, cairoDay, dayNumber, validateRequest, validateReview, withBedReturned, withBedTaken, withReview } from './rules';
import { MARKET_STORE, MarketStore } from './store';
import { VerificationService } from '../verification/verification.service';

const denied = (m = 'Not allowed.') => new HttpsError('permission-denied', m);
const unauth = () => new HttpsError('unauthenticated', 'Sign in first.');
const MAX_LIST = 500;

@Injectable()
export class MarketService {
  constructor(
    @Inject(MARKET_STORE) private readonly store: MarketStore,
    @Inject(LISTING_STORE) private readonly listings: ListingStore,
    @Inject(IDENTITY) private readonly identity: IdentityStore,
    @Inject(CLOCK) private readonly now: () => number,
    @Inject(NOTIFIER) private readonly notifier: Notifier,
    @Inject(CHAT_STORE) private readonly chat: ChatStore,
    private readonly verification: VerificationService,
  ) {}

  private async active(uid?: string) {
    if (!uid) throw unauth();
    const u = await this.identity.user(uid);
    if (!u) throw unauth();
    if (u.suspended) throw denied('This account is suspended.');
    return u;
  }

  // ---- visit and move-in requests ----

  async request(uid: string | undefined, data: any, mailVerified = false) {
    const me = await this.active(uid);
    if (me.role !== 'student') throw denied('Only students can ask to visit or book.');
    await this.verification.requireApprovedIfEnforced(uid);
    if (typeof data?.propertyId !== 'string' || !data.propertyId) throw new HttpsError('invalid-argument', 'Choose a place.');
    const t = this.now();
    const req = validateRequest(data, t);
    const target = await this.listings.get(data.propertyId);
    // Either side may have blocked the other.
    if (target && (await this.chat.blockedBetween(uid!, target.landlordId))) throw denied('You cannot send this request.');
    const id = await this.store.tx(`property:${data.propertyId}`, async (tx) => {
      const l = await tx.listing(data.propertyId);
      if (!l || !isLive(l)) throw new HttpsError('not-found', 'That place is not available.');
      if (l.landlordId === uid) throw new HttpsError('failed-precondition', 'This is your own listing.');
      const open = await tx.activeBookingsOf(uid!);
      if (open.length >= MAX_ACTIVE_PER_STUDENT) throw new HttpsError('resource-exhausted', `You can have ${MAX_ACTIVE_PER_STUDENT} open requests at most.`);
      if (open.some((b) => b.propertyId === l.id && b.kind === req.kind && b.date === req.date && b.timeSlot === req.timeSlot)) {
        throw new HttpsError('already-exists', 'You already asked for this day and time.');
      }
      return tx.insertBooking({
        propertyId: l.id, propertyTitle: l.title, propertyPhoto: (l.photos as string[] | undefined)?.[0] ?? '', propertyRent: l.monthlyRent,
        studentId: uid, studentName: me.name, studentPhone: me.phone ?? '', landlordId: l.landlordId,
        ...req, status: 'Pending', createdAt: t, updatedBy: uid, studentVerified: mailVerified && isUniversityEmail(me.email),
      });
    });
    const b = (await this.store.booking(id))!;
    await this.listings.bumpStat(b.propertyId, cairoDay(t), 'requests');
    const kind = String(b.kind);
    // The student is told it was sent, then the landlord that it arrived (as the Firestore triggers do).
    await this.notifier.tell({ uid: b.studentId, eventId: `booking-asked-${id}`, code: 'booking_asked', args: { kind, property: b.propertyTitle, date: b.date, bookingId: id } });
    await this.notifier.tell({ uid: b.landlordId, eventId: `booking-new-${id}`, code: 'booking_request', args: { kind, student: me.name, property: b.propertyTitle, date: b.date, time: b.timeSlot, bookingId: id } });
    return { id };
  }

  /** The student cancels or moves a request; the landlord accepts, rejects or cancels. */
  async change(uid: string | undefined, id: string, change: any) {
    await this.active(uid);
    const t = this.now();
    const result = await this.store.tx(`booking:${id}`, async (tx) => {
      const b = await tx.booking(id);
      if (!b) throw new HttpsError('not-found', 'No such request.');
      const actor = b.studentId === uid ? 'student' : b.landlordId === uid ? 'landlord' : null;
      if (!actor) throw denied('Not your request.');
      if (!change || typeof change !== 'object') throw new HttpsError('invalid-argument', 'Send the change.');
      const patch: Record<string, any> = applyChange(b, actor, { status: change.status, date: change.date, timeSlot: change.timeSlot, rejectReason: change.rejectReason, rejectNote: change.rejectNote }, t);
      // A block stops every change but ending the request.
      if (!['Cancelled', 'Rejected'].includes(patch.status) && (await this.chat.blockedBetween(b.studentId, b.landlordId))) throw denied('You cannot change this request.');
      const next = { ...b, ...patch };
      if (patch.status === 'Accepted') {
        // A visit slot is given once. Move-in has no slot to fight over.
        if (next.timeSlot !== 'Move-in' && (await tx.acceptedAt(b.propertyId, next.date, next.timeSlot, id)).length > 0) {
          throw new HttpsError('failed-precondition', 'That time is already taken by another visit.');
        }
        const listing = await tx.listing(b.propertyId);
        if (!listing || !isLive(listing)) throw new HttpsError('failed-precondition', 'The listing is not available.');
        if (b.kind === 'booking') {
          // A move-in holds one bed; none free, no accept.
          const bed = withBedTaken(listing);
          if (!bed) throw new HttpsError('failed-precondition', 'No beds are left.');
          await tx.patchListing(b.propertyId, bed);
          patch.bedTaken = true;
          await tx.putStay(`${b.propertyId}__${b.studentId}`, { propertyId: b.propertyId, studentId: b.studentId, landlordId: b.landlordId, fromDay: dayNumber(b.date), bookingId: id });
        }
      } else if (b.status === 'Accepted' && b.kind === 'booking') {
        if (b.bedTaken === true) {
          const listing = await tx.listing(b.propertyId);
          if (listing) await tx.patchListing(b.propertyId, withBedReturned(listing));
          patch.bedTaken = false;
        }
        // Leaving Accepted gives the stay back, unless the stay has begun (a review may rest on it).
        const stay = await tx.stay(`${b.propertyId}__${b.studentId}`);
        if (stay && stay.bookingId === id && Number(stay.fromDay) > cairoDay(t)) await tx.deleteStay(stay.id);
      }
      await tx.patchBooking(id, { ...patch, updatedBy: uid });
      return { booking: b, patch, other: actor === 'student' ? b.landlordId : b.studentId };
    });
    if (result.patch.status === 'Accepted' && result.booking.status !== 'Accepted') await this.listings.bumpStat(result.booking.propertyId, cairoDay(t), 'accepted');
    await this.notifier.tell({
      uid: result.other, eventId: `booking-${id}-${t}`, code: 'booking_status',
      args: { property: result.booking.propertyTitle, status: result.patch.status, date: result.patch.date ?? result.booking.date, time: result.patch.timeSlot ?? result.booking.timeSlot, bookingId: id },
    });
    return { id, ...result.patch };
  }

  /** Ends the waiting requests between two people (when one blocks the other). */
  async endPendingBetween(a: string, b: string) {
    const t = this.now();
    return this.store.tx(`pair:${[a, b].sort().join('|')}`, async (tx) => {
      const open = await tx.pendingBetween(a, b);
      for (const x of open) await tx.patchBooking(x.id, { status: 'Cancelled', updatedBy: 'system', closedAt: t });
      return open.length;
    });
  }

  async findBooking(id: string) { return this.store.booking(id); }

  async findReview(id: string) {
    const at = id.indexOf('__');
    if (at < 0) return null;
    return (await this.store.reviewsOf(id.slice(0, at), MAX_LIST)).find((r) => r.id === id) ?? null;
  }

  /** The earliest request this student made to this landlord, or null. Used by chat to know they have been in touch. */
  async firstRequestBetween(studentId: string, landlordId: string): Promise<number | null> {
    const times = (await this.store.bookingsOf(studentId, MAX_LIST)).filter((b) => b.studentId === studentId && b.landlordId === landlordId).map((b) => Number(b.createdAt) || 0);
    return times.length ? Math.min(...times) : null;
  }

  async mine(uid: string | undefined) {
    await this.active(uid);
    return this.store.bookingsOf(uid!, MAX_LIST);
  }

  async get(uid: string | undefined, id: string) {
    await this.active(uid);
    const b = await this.store.booking(id);
    if (!b || (b.studentId !== uid && b.landlordId !== uid && !(await this.identity.isAdmin(uid!)))) throw new HttpsError('not-found', 'No such request.');
    return b;
  }

  // ---- reviews ----

  /** Anyone signed in reads reviews. */
  async reviews(uid: string | undefined, propertyId: string) {
    if (!uid) throw unauth();
    return this.store.reviewsOf(propertyId, MAX_LIST);
  }

  /** Whether the caller may write a review of the place now: their stay has begun and they have not reviewed it yet. */
  async canReview(uid: string | undefined, propertyId: string) {
    await this.active(uid);
    const rid = `${propertyId}__${uid}`;
    return this.store.tx(`property:${propertyId}`, async (tx) => {
      const stay = await tx.stay(rid);
      return { canReview: !!stay && Number(stay.fromDay) <= cairoDay(this.now()) && !(await tx.review(rid)) };
    });
  }

  /** A student reviews a place once, after the stay they booked has begun. */
  async review(uid: string | undefined, propertyId: string, data: any, mailVerified = false) {
    const me = await this.active(uid);
    if (me.role !== 'student') throw denied('Only students can review.');
    await this.verification.requireApprovedIfEnforced(uid);
    const input = validateReview(data);
    const t = this.now();
    const rid = `${propertyId}__${uid}`;
    await this.store.tx(`property:${propertyId}`, async (tx) => {
      const l = await tx.listing(propertyId);
      if (!l) throw new HttpsError('not-found', 'No such listing.');
      const stay = await tx.stay(rid);
      if (!stay || Number(stay.fromDay) > cairoDay(t)) throw denied('You can review a place once your stay there has begun.');
      if (await tx.review(rid)) throw new HttpsError('already-exists', 'You already reviewed this place.');
      await tx.putReview(rid, { propertyId, userId: uid, userName: me.name, ...input, verifiedStudent: mailVerified && isUniversityEmail(me.email), createdAt: t });
      await tx.patchListing(propertyId, withReview(Number(l.rating) || 0, Number(l.reviewCount) || 0, input.rating, 1));
    });
    return { id: rid };
  }

  /** The author or an administrator removes a review; the listing's rating follows. */
  async removeReview(uid: string | undefined, propertyId: string, authorId: string) {
    await this.active(uid);
    if (authorId !== uid && !(await this.identity.isAdmin(uid!))) throw denied('Not your review.');
    const rid = `${propertyId}__${authorId}`;
    await this.store.tx(`property:${propertyId}`, async (tx) => {
      const r = await tx.review(rid);
      if (!r) throw new HttpsError('not-found', 'No such review.');
      await tx.deleteReview(rid);
      const l = await tx.listing(propertyId);
      if (l) await tx.patchListing(propertyId, withReview(Number(l.rating) || 0, Number(l.reviewCount) || 0, r.rating, -1));
    });
    return { status: 'deleted' };
  }

  // ---- favourites ----

  async favourite(uid: string | undefined, propertyId: string) {
    await this.active(uid);
    const l = await this.listings.get(propertyId);
    if (!l || !isLive(l)) throw new HttpsError('not-found', 'That place is not available.');
    if (await this.store.addFavourite(uid!, propertyId, this.now())) await this.listings.bumpStat(propertyId, cairoDay(this.now()), 'saves');
    return { saved: true };
  }

  async unfavourite(uid: string | undefined, propertyId: string) {
    await this.active(uid);
    await this.store.removeFavourite(uid!, propertyId);
    return { saved: false };
  }

  /** Every saved place's id, including ones students no longer see, so the list the person keeps does not shrink. */
  async favouriteIds(uid: string | undefined) {
    await this.active(uid);
    return this.store.favouritesOf(uid!, MAX_LIST);
  }

  /** Saved places that are still shown to students, without the owner's private fields. */
  async favourites(uid: string | undefined) {
    await this.active(uid);
    const out: Doc[] = [];
    for (const id of await this.store.favouritesOf(uid!, MAX_LIST)) {
      const l = await this.listings.get(id);
      if (l && isLive(l)) out.push(publicView(l));
    }
    return out;
  }
}
