import { Doc } from '../billing/store';

/** The listings port. Billing reads and patches the same rows inside its own units of work (BillingTx). */
export interface ListingStore {
  create(doc: Doc): Promise<string>;
  get(id: string): Promise<Doc | null>;
  /** Merges `patch` into the listing; false when there is no such listing. */
  update(id: string, patch: Doc): Promise<boolean>;
  remove(id: string): Promise<boolean>;
  /** Adds or replaces a listing under a given id (the data copy keeps Firestore's ids). */
  put(id: string, doc: Doc): Promise<void>;
  /** Counts one view by `uid` (at most once per listing and person); false when already counted. */
  addView(id: string, uid: string): Promise<boolean>;
  counts(): Promise<{ total: number; hidden: number; paused: number; featured: number }>;
  byLandlord(landlordId: string): Promise<Doc[]>;
  /** Listings students may see (not hidden, not paused), newest first, at most `limit`. */
  live(limit: number): Promise<Doc[]>;
}

export const LISTING_STORE = Symbol('LISTING_STORE');
