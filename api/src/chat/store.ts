import { Doc } from '../billing/store';

export type ReportKind = 'message' | 'review' | 'booking';

export const CHAT_STORE = Symbol('CHAT_STORE');

export interface ChatTx {
  thread(id: string): Promise<Doc | null>;
  putThread(id: string, doc: Doc): Promise<void>;
  insertMessage(doc: Doc): Promise<string>;
  /** Marks a thread's messages sent to `readerId` as read; returns how many changed. */
  markRead(threadId: string, readerId: string): Promise<number>;
  ticket(id: string): Promise<Doc | null>;
  insertTicket(doc: Doc): Promise<string>;
  patchTicket(id: string, patch: Doc): Promise<void>;
  insertTicketMessage(doc: Doc): Promise<string>;
}

export interface ChatStore {
  tx<T>(lockKey: string, fn: (tx: ChatTx) => Promise<T>): Promise<T>;
  thread(id: string): Promise<Doc | null>;
  threadsOf(uid: string, limit: number): Promise<Doc[]>;
  /** Oldest first; `after` skips messages up to that time. */
  messagesOf(threadId: string, limit: number, after?: number): Promise<Doc[]>;
  message(id: string): Promise<Doc | null>;
  removeMessage(id: string): Promise<boolean>;
  /** Messages the sender wrote since `since` (for the sending limit). */
  sentSince(senderId: string, since: number): Promise<number>;

  ticket(id: string): Promise<Doc | null>;
  ticketsOf(uid: string, limit: number): Promise<Doc[]>;
  /** For support staff: newest activity first, optionally one status. */
  allTickets(status: string | undefined, limit: number): Promise<Doc[]>;
  ticketMessages(ticketId: string, limit: number): Promise<Doc[]>;

  /** False when this report already exists. */
  addReport(id: string, doc: Doc): Promise<boolean>;
  /** Newest first. */
  reports(kind: ReportKind, statuses: string[], limit: number): Promise<Doc[]>;
  setReportStatus(id: string, status: string): Promise<boolean>;

  addBlock(uid: string, other: string, name: string, at: number): Promise<void>;
  removeBlock(uid: string, other: string): Promise<boolean>;
  blocksOf(uid: string): Promise<Doc[]>;
  /** Has either blocked the other? */
  blockedBetween(a: string, b: string): Promise<boolean>;
}
