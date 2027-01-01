import { Doc } from '../billing/store';

/** The listings port. Billing reads and patches the same rows inside its own units of work (BillingTx). */
export interface ListingStore {
  create(doc: Doc): Promise<string>;
  get(id: string): Promise<Doc | null>;
  /** Merges `patch` into the listing; false when there is no such listing. */
  update(id: string, patch: Doc): Promise<boolean>;
  /** Updates an inspection mark only when the listing still has the location the administrator reviewed. */
  setInspection(
    id: string,
    expected: { title: string; address: string; university: string; lat: number | null; lng: number | null },
    inspection: Doc | null,
  ): Promise<'updated' | 'changed' | 'missing'>;
  remove(id: string): Promise<boolean>;
  /** Adds or replaces a listing under a given id (the data copy keeps Firestore's ids). */
  put(id: string, doc: Doc): Promise<void>;
  /** Counts one view by `uid` (at most once per listing and person); false when already counted. */
  addView(id: string, uid: string): Promise<boolean>;
  /** Adds one to a listing's number for a day (`yyyymmdd`). */
  bumpStat(listingId: string, day: number, field: StatField): Promise<void>;
  /** A listing's days from `fromDay` on, oldest first. */
  dailyStats(listingId: string, fromDay: number, limit: number): Promise<Doc[]>;
  /** Every listing, hidden and paused too, the featured first, then the newest. */
  page(offset: number, limit: number): Promise<{ total: number; items: Doc[] }>;
  counts(): Promise<{ total: number; hidden: number; paused: number; featured: number }>;
  byLandlord(landlordId: string): Promise<Doc[]>;
  /** Listings students may see (not hidden, not paused), newest first, at most `limit`. */
  live(limit: number): Promise<Doc[]>;
}

export type StatField = 'views' | 'saves' | 'requests' | 'accepted';

export const LISTING_STORE = Symbol('LISTING_STORE');
