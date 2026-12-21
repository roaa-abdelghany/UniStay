// Copies users, administrators, listings, requests, stays, reviews, saved places, chat, support and blocks from
// Firestore into this API's database. It only READS Firestore. Run it for an area BEFORE turning the area's flag on:
// afterwards it would overwrite what people did through the API.
//
//   Rehearsal on the emulator:  FIRESTORE_EMULATOR_HOST=127.0.0.1:18080 GCLOUD_PROJECT=demo-unistay \
//                               npx ts-node scripts/copy-firestore.ts --memory
//   Count only (no writes):     add --dry-run
//   Real database:              DATABASE_URL=postgres://... npx ts-node scripts/copy-firestore.ts
//   Production Firestore:       also GOOGLE_APPLICATION_CREDENTIALS=<service account key> and --production
//
// Without FIRESTORE_EMULATOR_HOST it refuses to run unless you pass --production, so a rehearsal can never touch the real project by mistake.
import 'reflect-metadata';
import { initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { PgBillingStore } from '../src/billing/pg.store';
import { MemoryDb } from '../src/common/memory.db';
import { MemoryIdentityStore } from '../src/identity/memory.identity';
import { PgIdentityStore } from '../src/identity/pg.identity';
import { MemoryListingStore } from '../src/listings/memory.listings';
import { PgListingStore } from '../src/listings/pg.listings';
import { ActivitySource, copyActivity } from '../src/migrate/activity';
import { BillingSource, copyBilling } from '../src/migrate/billing';
import { MemoryBillingStore } from '../src/billing/memory.store';
import { Source, copyFirestore } from '../src/migrate/firestore';
import { ActivityTarget, MemoryActivityTarget, PgActivityTarget, PgBillingTarget, BillingTarget } from '../src/migrate/target';

const args = new Set(process.argv.slice(2));

/** Firestore timestamps become milliseconds; everything else is kept as it is. */
function plain(v: any): any {
  if (v && typeof v === 'object') {
    if (typeof v.toMillis === 'function') return v.toMillis();
    if (Array.isArray(v)) return v.map(plain);
    if (v.constructor === Object) return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, plain(x)]));
  }
  return v;
}

/** For rehearsals: writes into the memory store. */
function memoryBillingTarget(store: MemoryBillingStore): BillingTarget {
  let receipts = 0;
  return {
    putCatalog: (d) => store.saveCatalog(d),
    putOrder: async (id, d) => void store.orders.set(id, d),
    putBilling: async (id, d) => void store.billings.set(id, d),
    putPromotion: async (id, d) => void store.promotions.set(id, d),
    putPayment: async (id, d) => void store.payments.set(id, d),
    raiseReceiptCounter: async (n) => void (receipts = Math.max(receipts, n)),
  };
}

async function main() {
  const onEmulator = !!process.env.FIRESTORE_EMULATOR_HOST;
  if (!onEmulator && !args.has('--production')) throw new Error('No FIRESTORE_EMULATOR_HOST: pass --production if you really mean to read the real Firestore.');
  const app = initializeApp({ projectId: process.env.GCLOUD_PROJECT || process.env.FIREBASE_PROJECT_ID });
  const fs = getFirestore(app);
  console.log(`Reading from ${onEmulator ? `the emulator ${process.env.FIRESTORE_EMULATOR_HOST}` : `PRODUCTION project ${app.options.projectId}`}`);

  const pages = (col: string) => ({
    async *[Symbol.asyncIterator]() {
      let last: any;
      for (;;) {
        let q = fs.collection(col).orderBy('__name__').limit(500);
        if (last) q = q.startAfter(last);
        const snap = await q.get();
        if (snap.empty) return;
        for (const d of snap.docs) yield d;
        last = snap.docs[snap.docs.length - 1];
      }
    },
  });
  const source: Source = {
    async *users() { for await (const d of pages('users')) yield [d.id, plain(d.data())] as [string, Record<string, any>]; },
    async *listings() { for await (const d of pages('properties')) yield [d.id, plain(d.data())] as [string, Record<string, any>]; },
    async *admins() { for await (const d of pages('admins')) yield d.id; },
  };

  const rows = (col: string) => (async function* () {
    for await (const d of pages(col)) yield [d.id, plain(d.data())] as [string, Record<string, any>];
  })();
  const activity: ActivitySource = {
    users: () => rows('users'),
    bookings: () => rows('bookings'),
    stays: () => rows('stays'),
    reviews: () => rows('reviews'),
    messages: () => rows('messages'),
    tickets: () => rows('supportTickets'),
    ticketMessages: (id) => rows(`supportTickets/${id}/messages`),
    async *blocks() {
      for await (const u of pages('users')) {
        for await (const d of pages(`users/${u.id}/blocked`)) yield [u.id, d.id, plain(d.data())] as [string, string, Record<string, any>];
      }
    },
  };

  const one = async (path: string) => {
    const d = await fs.doc(path).get();
    return d.exists ? (plain(d.data()) as Record<string, any>) : null;
  };
  const billingSource: BillingSource = {
    catalog: () => one('billingCatalog/config'),
    counter: async () => Number((await one('counters/orders'))?.n) || 0,
    orders: () => rows('orders'),
    billings: () => rows('landlordBilling'),
    promotions: () => rows('promotions'),
    payments: () => rows('payments'),
  };

  let target;
  let billingTarget: BillingTarget;
  let activityTarget: ActivityTarget;
  let close = async () => undefined as unknown;
  if (args.has('--memory') || args.has('--dry-run') && !process.env.DATABASE_URL) {
    const db = new MemoryDb();
    target = { identity: new MemoryIdentityStore(db), listings: new MemoryListingStore(db) };
    activityTarget = new MemoryActivityTarget(db);
    billingTarget = memoryBillingTarget(new MemoryBillingStore(db));
  } else {
    if (!process.env.DATABASE_URL) throw new Error('Set DATABASE_URL (or use --memory for a rehearsal).');
    const pg = await PgBillingStore.connect(process.env.DATABASE_URL);
    target = { identity: new PgIdentityStore(pg.pool), listings: new PgListingStore(pg.pool) };
    activityTarget = new PgActivityTarget(pg.pool);
    billingTarget = new PgBillingTarget(pg.pool);
    close = () => pg.close();
  }
  const report = await copyFirestore(source, target, { dryRun: args.has('--dry-run') });
  console.log(JSON.stringify(report, null, 2));
  console.log(JSON.stringify(await copyActivity(activity, { ...target, activity: activityTarget }, { dryRun: args.has('--dry-run') }), null, 2));
  // Billing is separate: run it (--billing) only when you move payments, with online payment switched off.
  if (args.has('--billing')) console.log(JSON.stringify(await copyBilling(billingSource, billingTarget, { dryRun: args.has('--dry-run') }), null, 2));
  await close();
}

main().catch((e) => { console.error(e.message ?? e); process.exit(1); });
