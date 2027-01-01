import { Inject, Injectable } from '@nestjs/common';
import { BillingService } from '../billing/billing.service';
import { CLOCK, Doc } from '../billing/store';
import { HttpsError } from '../common/errors';
import { IDENTITY, IdentityStore } from '../identity/store';
import { OWNER_KEYS, SearchFilters, isCalendarDay, isLive, publicView, searchListings, validateListing } from './rules';
import { MARKET_STORE, MarketStore } from '../market/store';
import { cairoDay } from '../market/rules';
import { LISTING_STORE, ListingStore } from './store';
import { VerificationService } from '../verification/verification.service';

const denied = (m = 'Not allowed.') => new HttpsError('permission-denied', m);
const MAX_LISTINGS_PER_LANDLORD = 100;
const SEARCH_POOL = 2000;

@Injectable()
export class ListingsService {
  constructor(
    @Inject(LISTING_STORE) private readonly store: ListingStore,
    @Inject(IDENTITY) private readonly identity: IdentityStore,
    @Inject(CLOCK) private readonly now: () => number,
    private readonly billing: BillingService,
    @Inject(MARKET_STORE) private readonly market: MarketStore,
    private readonly verification: VerificationService,
  ) {}

  private async requireLandlord(uid?: string) {
    if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.');
    const user = await this.identity.user(uid);
    if (user?.role !== 'landlord') throw denied('Only landlords can list a place.');
    if (user.suspended) throw denied('This account is suspended.');
    return user;
  }

  private async isStaff(uid?: string) {
    return !!uid && (await this.identity.isAdmin(uid));
  }

  async create(uid: string | undefined, data: any) {
    const user = await this.requireLandlord(uid);
    await this.verification.requireApprovedIfEnforced(uid);
    const clean = validateListing(data, { partial: false });
    if ((await this.store.byLandlord(uid!)).length >= MAX_LISTINGS_PER_LANDLORD) {
      throw new HttpsError('resource-exhausted', `At most ${MAX_LISTINGS_PER_LANDLORD} listings per account.`);
    }
    const doc: Doc = {
      // The server's own fields come last, so nothing the owner sent can set them.
      ...clean,
      landlordId: uid, landlordName: user.name, createdAt: this.now(),
      hidden: false, paused: false, featured: false, landlordVerified: false,
      rating: 0, reviewCount: 0, views: 0, favoritesCount: 0,
    };
    const id = await this.store.create(doc);
    // A listing made over the plan's allowance is paused at once (nothing is deleted); the owner is told.
    await this.billing.reconcileSlots(uid!, { immediate: true }).catch((e) => console.error('slots check failed', e));
    return { id };
  }

  async update(uid: string | undefined, id: string, data: any) {
    await this.requireLandlord(uid);
    await this.verification.requireApprovedIfEnforced(uid);
    const existing = await this.store.get(id);
    if (!existing || existing.landlordId !== uid) throw denied('Not your listing.');
    // `validateListing` keeps only the owner's keys, so hidden, paused, featured ... cannot be changed from here.
    const clean = validateListing(data, { partial: true });
    for (const k of Object.keys(clean)) if (!(OWNER_KEYS as readonly string[]).includes(k)) delete clean[k];
    await this.store.update(id, clean);
    return { id };
  }

  async remove(uid: string | undefined, id: string) {
    if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.');
    const existing = await this.store.get(id);
    if (!existing) throw new HttpsError('not-found', 'No such listing.');
    if (existing.landlordId !== uid && !(await this.isStaff(uid))) throw denied('Not your listing.');
    await this.store.remove(id);
    // Fewer listings may bring paused ones back.
    await this.billing.reconcileSlots(existing.landlordId).catch(() => undefined);
    return { status: 'deleted' };
  }

  /** One listing. Students see only live ones, without the owner's private fields; the owner and staff see all. */
  async get(uid: string | undefined, id: string) {
    const l = await this.store.get(id);
    if (!l) throw new HttpsError('not-found', 'No such listing.');
    if (l.landlordId === uid || (await this.isStaff(uid))) return l;
    if (!isLive(l)) throw new HttpsError('not-found', 'No such listing.');
    return publicView(l);
  }

  /**
   * The owner's phone number: for the owner, administrators, and a student who has an accepted request or a stay at the
   * listing. Anyone else is refused (the apps show "no number yet").
   */
  async contact(uid: string | undefined, id: string) {
    if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.');
    const l = await this.store.get(id);
    if (!l) throw new HttpsError('not-found', 'No such listing.');
    const allowed = l.landlordId === uid || (await this.isStaff(uid)) || (await this.market.hasAccess(uid, id));
    if (!allowed) throw denied('The number is shared once a visit or a stay is accepted.');
    return { phone: typeof l.landlordPhone === 'string' ? l.landlordPhone : '' };
  }

  /** Counts one view by a signed-in person (once per listing); never the owner's own. */
  async view(uid: string | undefined, id: string) {
    if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.');
    const l = await this.store.get(id);
    if (!l || !isLive(l) || l.landlordId === uid) return { counted: false };
    const counted = await this.store.addView(id, uid);
    if (counted) await this.store.bumpStat(id, cairoDay(this.now()), 'views');
    return { counted };
  }

  async mine(uid: string | undefined) {
    await this.requireLandlord(uid);
    return (await this.store.byLandlord(uid!)).sort((a, b) => (b.createdAt ?? 0) - (a.createdAt ?? 0));
  }

  async search(filters: SearchFilters) {
    const r = searchListings(await this.store.live(SEARCH_POOL), filters);
    return { total: r.total, items: r.items.map(publicView) };
  }

  /** A listing's numbers per day, for its owner (and administrators). */
  async stats(uid: string | undefined, id: string, fromDay: number) {
    if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.');
    const l = await this.store.get(id);
    if (!l) throw new HttpsError('not-found', 'No such listing.');
    if (l.landlordId !== uid && !(await this.isStaff(uid))) throw denied('Not your listing.');
    return this.store.dailyStats(id, fromDay, 400);
  }

  /** Every listing for moderation. */
  async all(uid: string | undefined, offset: number, limit: number) {
    if (!(await this.isStaff(uid))) throw denied('Only administrators can do this.');
    return this.store.page(Math.max(0, Math.trunc(offset)), Math.max(1, Math.min(Math.trunc(limit), 100)));
  }

  async setFeatured(uid: string | undefined, id: string, featured: boolean) {
    if (!(await this.isStaff(uid))) throw denied('Only administrators can do this.');
    if (!(await this.store.update(id, { featured }))) throw new HttpsError('not-found', 'No such listing.');
    return { id, featured };
  }

  /** An administrator hides or shows a listing (a report, a rule broken). Logged by the caller's audit trail. */
  async setHidden(uid: string | undefined, id: string, hidden: boolean) {
    if (!(await this.isStaff(uid))) throw denied('Only administrators can do this.');
    if (!(await this.store.update(id, { hidden: hidden === true }))) throw new HttpsError('not-found', 'No such listing.');
    return { id, hidden: hidden === true };
  }

  /** Inspection marks are server-owned and invalidated when the reviewed listing details changed. */
  async setInspection(uid: string | undefined, id: string, body: any) {
    if (!(await this.isStaff(uid))) throw denied('Only administrators can do this.');
    const expected = body?.expected;
    const hasLat = expected?.lat === null || typeof expected?.lat === 'number';
    const hasLng = expected?.lng === null || typeof expected?.lng === 'number';
    if (!expected || typeof expected !== 'object' ||
      typeof expected.title !== 'string' || typeof expected.address !== 'string' ||
      typeof expected.university !== 'string' ||
      !hasLat || !hasLng ||
      (expected.lat === null) !== (expected.lng === null) ||
      (typeof expected.lat === 'number' && (expected.lat < -90 || expected.lat > 90)) ||
      (typeof expected.lng === 'number' && (expected.lng < -180 || expected.lng > 180))) {
      throw new HttpsError('invalid-argument', 'The listing details being inspected are required.');
    }
    let inspection: Doc | null = null;
    if (body.inspection !== null) {
      const value = body.inspection;
      if (!value || typeof value !== 'object' || !isCalendarDay(value.date) ||
        value.date > new Date(this.now() + 2 * 60 * 60 * 1000).toISOString().slice(0, 10) ||
        typeof value.note !== 'string' || value.note.trim().length < 1 || value.note.length > 200) {
        throw new HttpsError('invalid-argument', 'Inspection needs a valid date and a note up to 200 characters.');
      }
      inspection = { date: value.date, note: value.note.trim(), at: this.now() };
    }
    const result = await this.store.setInspection(id, expected, inspection);
    if (result === 'missing') throw new HttpsError('listingUnavailable', 'This listing is no longer available.');
    if (result === 'changed') throw new HttpsError('listingChanged', 'The listing changed. Check it again before marking it.');
    return { id, inspection };
  }
}
