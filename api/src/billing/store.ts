// The storage port of the billing module. The Cloud Functions keep these in Firestore; here they are behind this
// interface so the service holds no SQL. Two adapters: memory.store.ts (tests, and a database-free dev run) and
// pg.store.ts (PostgreSQL). test/store.contract.ts runs the same checks against both.

export type Doc = Record<string, any>;

/** What one atomic unit of work may touch. Everything the service does to money happens in one of these. */
export interface BillingTx {
  order(id: string): Promise<Doc | null>;
  putOrder(id: string, patch: Doc): Promise<void>;
  billing(landlordId: string): Promise<Doc | null>;
  putBilling(landlordId: string, patch: Doc): Promise<void>;
  listing(id: string): Promise<Doc | null>;
  patchListing(id: string, patch: Doc, remove?: string[]): Promise<void>;
  putPromotion(orderId: string, doc: Doc): Promise<void>;
  /** The next receipt number (1, 2, 3 ...), never given twice. */
  nextReceiptNumber(): Promise<number>;
  log(entry: { adminId: string; action: string; targetId: string; summary: string; at: number }): Promise<void>;
}

export interface UserInfo {
  id: string;
  role: string;
  name: string;
  email: string;
  phone: string;
  suspended: boolean;
}

export interface BillingStore {
  /** Runs `fn` as one atomic unit: all of it or none. Two at once on the same rows are serialised. */
  tx<T>(fn: (t: BillingTx) => Promise<T>): Promise<T>;

  catalog(): Promise<Doc | null>;
  saveCatalog(catalog: Doc): Promise<void>;

  user(id: string): Promise<UserInfo | null>;
  isAdmin(id: string): Promise<boolean>;

  order(id: string): Promise<Doc | null>;
  createOrder(order: Doc): Promise<string>;
  ordersOf(landlordId: string, statuses?: string[]): Promise<Doc[]>;
  ordersSince(since: number, limit: number): Promise<Doc[]>;
  ordersByStatus(status: string | null, limit: number): Promise<Doc[]>;

  /** Stores a provider payment once. False when that payment id was already stored. */
  createPayment(id: string, payment: Doc): Promise<boolean>;
  patchPayment(id: string, patch: Doc): Promise<void>;
  paymentsOf(orderId: string): Promise<Doc[]>;
  paymentsSince(since: number, limit: number): Promise<Doc[]>;

  listing(id: string): Promise<Doc | null>;
}

/** Tells a landlord something (a notice in the app, a push). Phase 5 connects it to the real thing. */
export interface Notifier {
  tell(notice: { uid: string; eventId: string; code: string; args: Record<string, string> }): Promise<void>;
}

export const BILLING_STORE = Symbol('BILLING_STORE');
export const NOTIFIER = Symbol('NOTIFIER');
export const CLOCK = Symbol('CLOCK');
export const PROVIDERS = Symbol('PROVIDERS');
