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
import { PgChatStore } from './chat/pg.chat';
import { MemoryMarketStore } from './market/memory.market';
import { PgMarketStore } from './market/pg.market';
import { FirestoreNotifier, firestoreSink } from './notify/firestore.notifier';
import { MemoryListingStore } from './listings/memory.listings';
import { PgListingStore } from './listings/pg.listings';
import { R2ObjectStorage } from './storage/r2-object-storage';
import { MemoryPrivateFileStore } from './storage/memory.store';
import { PgPrivateFileStore } from './storage/pg.store';
import { PrivateFilesService } from './storage/private-files.service';
import { MemoryVerificationStore } from './verification/memory.store';
import { PgVerificationStore } from './verification/pg.store';

const UPKEEP_EVERY_MS = 6 * 60 * 60 * 1000;

async function main() {
  if (!process.env.FIREBASE_PROJECT_ID) throw new Error('Set FIREBASE_PROJECT_ID to enable Firebase Authentication.');
  let parts;
  if (process.env.DATABASE_URL) {
    const store = await PgBillingStore.connect(process.env.DATABASE_URL);
    parts = {
      store, identity: new PgIdentityStore(store.pool), listings: new PgListingStore(store.pool),
      market: new PgMarketStore(store.pool), chat: new PgChatStore(store.pool),
      privateFiles: new PgPrivateFileStore(store.pool), verifications: new PgVerificationStore(store.pool),
      objectStorage: new R2ObjectStorage(), eraser: new PgEraser(store.pool),
    };
  } else {
    console.warn('No DATABASE_URL: using the in-memory store. Nothing is kept.');
    const db = new MemoryDb();
    parts = {
      db, store: new MemoryBillingStore(db), identity: new MemoryIdentityStore(db),
      listings: new MemoryListingStore(db), market: new MemoryMarketStore(db), chat: new MemoryChatStore(db),
      privateFiles: new MemoryPrivateFileStore(db), objectStorage: new R2ObjectStorage(),
      verifications: new MemoryVerificationStore(db, new MemoryPrivateFileStore(db)),
    };
  }
  // NOTIFY_VIA_FIRESTORE=1 (with FIREBASE_PROJECT_ID and Google credentials): notices go to people through Firestore and FCM.
  const notifier = process.env.NOTIFY_VIA_FIRESTORE === '1' && process.env.FIREBASE_PROJECT_ID ? new FirestoreNotifier(firestoreSink(process.env.FIREBASE_PROJECT_ID)) : undefined;
  const app = await NestFactory.create(buildModule({ ...parts, notifier, firebase: new FirebaseVerifier(process.env.FIREBASE_PROJECT_ID) }));
  const corsOrigins = (process.env.API_CORS_ORIGINS || 'https://unistay-admin.duckdns.org')
    .split(',').map((origin) => origin.trim()).filter(Boolean);
  app.enableCors({
    origin: corsOrigins,
    methods: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS'],
    allowedHeaders: ['Accept', 'Authorization', 'Content-Type'],
    credentials: false,
  });
  app.enableShutdownHooks();
  // Every upkeep step is safe to repeat after a restart.
  const billing = app.get(BillingService);
  const privateFiles = app.get(PrivateFilesService);
  const removeReceipt = (path: string) => privateFiles.remove(path);
  const upkeep = () => billing.runUpkeep(removeReceipt).then((r) => console.log('upkeep', r), (e) => console.error('upkeep failed', e));
  const verificationUpkeep = () => privateFiles.verificationUpkeep()
    .then((r) => console.log('verification upkeep', r), (e) => console.error('verification upkeep failed', e));
  setTimeout(upkeep, 60_000).unref();
  setInterval(upkeep, UPKEEP_EVERY_MS).unref();
  setTimeout(verificationUpkeep, 60_000).unref();
  setInterval(verificationUpkeep, UPKEEP_EVERY_MS).unref();
  await app.listen(Number(process.env.PORT) || 3000);
}
main();
