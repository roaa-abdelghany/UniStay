import { Doc } from '../billing/store';

export const MARKET_STORE = Symbol('MARKET_STORE');

/** What one unit of work may read and write. Everything inside `tx` happens together or not at all. */
export interface MarketTx {
  listing(id: string): Promise<Doc | null>;
  patchListing(id: string, patch: Doc): Promise<void>;
  booking(id: string): Promise<Doc | null>;
  insertBooking(doc: Doc): Promise<string>;
  patchBooking(id: string, patch: Doc): Promise<void>;
  /** A student's requests that are Pending or Accepted. */
  activeBookingsOf(studentId: string): Promise<Doc[]>;
  /** Accepted requests holding one day and time slot of a listing (other than `exceptId`). */
  acceptedAt(propertyId: string, date: string, timeSlot: string, exceptId: string): Promise<Doc[]>;
  /** Pending requests between two people, either way round. */
  pendingBetween(a: string, b: string): Promise<Doc[]>;
  stay(id: string): Promise<Doc | null>;
  putStay(id: string, doc: Doc): Promise<void>;
  deleteStay(id: string): Promise<void>;
  review(id: string): Promise<Doc | null>;
  putReview(id: string, doc: Doc): Promise<void>;
  deleteReview(id: string): Promise<void>;
}

export interface MarketStore {
  /** `lockKey` names what the work touches (a booking, a listing); work on the same key never overlaps. */
  tx<T>(lockKey: string, fn: (tx: MarketTx) => Promise<T>): Promise<T>;
  booking(id: string): Promise<Doc | null>;
  /** Requests where the person is the student or the landlord, newest first. */
  bookingsOf(uid: string, limit: number): Promise<Doc[]>;
  reviewsOf(propertyId: string, limit: number): Promise<Doc[]>;
  /** Saves a favourite; false when it was already saved. */
  addFavourite(uid: string, propertyId: string, at: number): Promise<boolean>;
  removeFavourite(uid: string, propertyId: string): Promise<boolean>;
  /** Listing ids, most recently saved first. */
  favouritesOf(uid: string, limit: number): Promise<string[]>;
}
