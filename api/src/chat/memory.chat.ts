import { Doc } from '../billing/store';
import { MemoryDb, clone } from '../common/memory.db';
import { ChatStore, ChatTx } from './store';

export class MemoryChatStore implements ChatStore {
  constructor(private readonly db: MemoryDb = new MemoryDb()) {}

  private withId = (m: Map<string, Doc>, id: string): Doc | null => (m.has(id) ? { id, ...clone(m.get(id)!) } : null);
  private all = (m: Map<string, Doc>) => [...m.keys()].map((id) => this.withId(m, id)!);

  tx<T>(_lockKey: string, fn: (tx: ChatTx) => Promise<T>): Promise<T> {
    const db = this.db;
    const withId = this.withId;
    const run = db.queue.then(async () => {
      const copy = (m: Map<string, Doc>) => new Map([...m].map(([k, v]) => [k, clone(v)]));
      const th = copy(db.threads), ms = copy(db.messages), tk = copy(db.tickets), tm = copy(db.ticketMessages);
      const t: ChatTx = {
        thread: async (id) => withId(th, id),
        putThread: async (id, doc) => { th.set(id, clone(doc)); },
        insertMessage: async (doc) => { const id = `msg_${++db.seq}`; ms.set(id, clone(doc)); return id; },
        markRead: async (threadId, readerId) => {
          let n = 0;
          for (const m of ms.values()) if (m.threadId === threadId && m.receiverId === readerId && m.read === false) { m.read = true; n++; }
          return n;
        },
        ticket: async (id) => withId(tk, id),
        insertTicket: async (doc) => { const id = `tkt_${++db.seq}`; tk.set(id, clone(doc)); return id; },
        patchTicket: async (id, patch) => { tk.set(id, { ...tk.get(id)!, ...clone(patch) }); },
        insertTicketMessage: async (doc) => { const id = `tm_${++db.seq}`; tm.set(id, clone(doc)); return id; },
      };
      const out = await fn(t);
      const swap = (target: Map<string, Doc>, from: Map<string, Doc>) => { target.clear(); from.forEach((v, k) => target.set(k, v)); };
      swap(db.threads, th); swap(db.messages, ms); swap(db.tickets, tk); swap(db.ticketMessages, tm);
      return out;
    });
    db.queue = run.catch(() => undefined);
    return run;
  }

  async thread(id: string) { return this.withId(this.db.threads, id); }
  async threadsOf(uid: string, limit: number) {
    return this.all(this.db.threads).filter((t) => t.studentId === uid || t.landlordId === uid)
      .sort((a, b) => (b.lastAt ?? 0) - (a.lastAt ?? 0)).slice(0, limit);
  }
  async messagesOf(threadId: string, limit: number, after = 0) {
    return this.all(this.db.messages).filter((m) => m.threadId === threadId && m.createdAt > after)
      .sort((a, b) => a.createdAt - b.createdAt || String(a.id).localeCompare(String(b.id), undefined, { numeric: true })).slice(-limit);
  }
  async message(id: string) { return this.withId(this.db.messages, id); }
  async removeMessage(id: string) { return this.db.messages.delete(id); }
  async sentSince(senderId: string, since: number) {
    return this.all(this.db.messages).filter((m) => m.senderId === senderId && m.createdAt > since).length;
  }

  async ticket(id: string) { return this.withId(this.db.tickets, id); }
  async ticketsOf(uid: string, limit: number) {
    return this.all(this.db.tickets).filter((t) => t.userId === uid).sort((a, b) => b.updatedAt - a.updatedAt).slice(0, limit);
  }
  async allTickets(status: string | undefined, limit: number) {
    return this.all(this.db.tickets).filter((t) => !status || t.status === status).sort((a, b) => b.updatedAt - a.updatedAt).slice(0, limit);
  }
  async ticketMessages(ticketId: string, limit: number) {
    return this.all(this.db.ticketMessages).filter((m) => m.ticketId === ticketId).sort((a, b) => a.createdAt - b.createdAt).slice(0, limit);
  }

  async addReport(id: string, doc: Doc) {
    if (this.db.messageReports.has(id)) return false;
    this.db.messageReports.set(id, clone(doc));
    return true;
  }
  async reports(statuses: string[], limit: number) {
    return this.all(this.db.messageReports).filter((x) => statuses.includes(x.status)).sort((a, b) => b.createdAt - a.createdAt).slice(0, limit);
  }
  async setReportStatus(id: string, status: string) {
    const r = this.db.messageReports.get(id);
    if (!r) return false;
    this.db.messageReports.set(id, { ...r, status });
    return true;
  }

  async addBlock(uid: string, other: string, name: string, at: number) { this.db.blocks.set(`${uid}__${other}`, { uid, other, name, at }); }
  async removeBlock(uid: string, other: string) { return this.db.blocks.delete(`${uid}__${other}`); }
  async blocksOf(uid: string) { return [...this.db.blocks.values()].filter((b) => b.uid === uid).sort((a, b) => b.at - a.at).map((b) => clone(b)); }
  async blockedBetween(a: string, b: string) { return this.db.blocks.has(`${a}__${b}`) || this.db.blocks.has(`${b}__${a}`); }
}
