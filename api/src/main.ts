import 'reflect-metadata';
import { NestFactory } from '@nestjs/core';
import { FirebaseVerifier } from './auth/firebase';
import { buildModule } from './app.module';
import { BillingService } from './billing/billing.service';
import { MemoryBillingStore } from './billing/memory.store';
import { PgBillingStore } from './billing/pg.store';
import { MemoryDb } from './common/memory.db';
import { MemoryIdentityStore } from './identity/memory.identity';
import { PgIdentityStore } from './identity/pg.identity';
import { MemoryChatStore } from './chat/memory.chat';
import { PgEraser } from './account/eraser';
import { storageReceiptRemover } from './billing/receipts';
import { PgChatStore } from './chat/pg.chat';
import { MemoryMarketStore } from './market/memory.market';
import { PgMarketStore } from './market/pg.market';
import { FirestoreNotifier, firestoreSink } from './notify/firestore.notifier';
import { MemoryListingStore } from './listings/memory.listings';
import { PgListingStore } from './listings/pg.listings';

const UPKEEP_EVERY_MS = 6 * 60 * 60 * 1000;

async function main() {
  if (!process.env.JWT_SECRET || process.env.JWT_SECRET.length < 32) {
    throw new Error('Set JWT_SECRET to a random string of at least 32 characters.');
  }
  let parts;
  if (process.env.DATABASE_URL) {
    const store = await PgBillingStore.connect(process.env.DATABASE_URL);
    parts = { store, identity: new PgIdentityStore(store.pool), listings: new PgListingStore(store.pool), market: new PgMarketStore(store.pool), chat: new PgChatStore(store.pool), eraser: new PgEraser(store.pool) };
  } else {
    console.warn('No DATABASE_URL: using the in-memory store. Nothing is kept.');
    const db = new MemoryDb();
    parts = { db, store: new MemoryBillingStore(db), identity: new MemoryIdentityStore(db), listings: new MemoryListingStore(db), market: new MemoryMarketStore(db), chat: new MemoryChatStore(db) };
  }
  // NOTIFY_VIA_FIRESTORE=1 (with FIREBASE_PROJECT_ID and Google credentials): notices go to people through Firestore and FCM.
  const notifier = process.env.NOTIFY_VIA_FIRESTORE === '1' && process.env.FIREBASE_PROJECT_ID ? new FirestoreNotifier(firestoreSink(process.env.FIREBASE_PROJECT_ID)) : undefined;
  const app = await NestFactory.create(buildModule({ ...parts, notifier, firebase: process.env.FIREBASE_PROJECT_ID ? new FirebaseVerifier(process.env.FIREBASE_PROJECT_ID) : null }));
  app.enableShutdownHooks();
  // Ends boosts, warns of ending plans, pauses listings over the plan and removes old receipts. Every step is safe to
  // repeat, so a restart or a second process does no harm.
  const billing = app.get(BillingService);
  // Receipt pictures are removed 90 days after a decision when FIREBASE_STORAGE_BUCKET (and Google credentials) are set.
  const removeReceipt = process.env.FIREBASE_STORAGE_BUCKET ? storageReceiptRemover(process.env.FIREBASE_STORAGE_BUCKET) : undefined;
  const upkeep = () => billing.runUpkeep(removeReceipt).then((r) => console.log('upkeep', r), (e) => console.error('upkeep failed', e));
  setTimeout(upkeep, 60_000).unref();
  setInterval(upkeep, UPKEEP_EVERY_MS).unref();
  await app.listen(Number(process.env.PORT) || 3000);
}
main();
