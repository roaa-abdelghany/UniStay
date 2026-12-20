import { Doc } from '../billing/store';
import { RefreshRecord, UserRecord } from '../identity/store';

/** The data of a run without a database. Every memory store shares one, as the PostgreSQL ones share one database. */
export class MemoryDb {
  readonly users = new Map<string, UserRecord>();
  readonly admins = new Set<string>();
  readonly refresh = new Map<string, RefreshRecord>();
  readonly listings = new Map<string, Doc>();
  seq = 0;
}

export const clone = <T>(v: T): T => (v === null || v === undefined ? v : structuredClone(v));
