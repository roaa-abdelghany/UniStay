import { Doc } from '../billing/store';
import { RefreshRecord, UserRecord } from '../identity/store';
import type { PrivateFile } from '../storage/store';
import type { VerificationRecord } from '../verification/store';

/** The data of a run without a database. Every memory store shares one, as the PostgreSQL ones share one database. */
export class MemoryDb {
  readonly users = new Map<string, UserRecord>();
  readonly admins = new Set<string>();
  readonly refresh = new Map<string, RefreshRecord>();
  readonly listings = new Map<string, Doc>();
  seq = 0;
  /** Units of work of every memory store run one after another through this, like row locks do in PostgreSQL. */
  queue: Promise<unknown> = Promise.resolve();
  readonly bookings = new Map<string, Record<string, any>>();
  readonly stays = new Map<string, Record<string, any>>();
  readonly reviews = new Map<string, Record<string, any>>();
  readonly favourites = new Map<string, Record<string, any>>();
  readonly threads = new Map<string, Record<string, any>>();
  readonly messages = new Map<string, Record<string, any>>();
  readonly tickets = new Map<string, Record<string, any>>();
  readonly ticketMessages = new Map<string, Record<string, any>>();
  readonly dailyStats = new Map<string, Record<string, any>>();
  readonly views = new Set<string>();
  readonly reports = new Map<string, Record<string, any>>();
  readonly messageReports = new Map<string, Record<string, any>>();
  readonly blocks = new Map<string, Record<string, any>>();
  readonly verifications = new Map<string, VerificationRecord>();
  readonly privateFiles = new Map<string, PrivateFile>();
  readonly verificationLog: Record<string, any>[] = [];
  verificationEnforced = false;
}

export const clone = <T>(v: T): T => (v === null || v === undefined ? v : structuredClone(v));
