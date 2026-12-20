import 'reflect-metadata';
import { NestFactory } from '@nestjs/core';
import { buildModule } from './app.module';
import { MemoryBillingStore } from './billing/memory.store';
import { PgBillingStore } from './billing/pg.store';

async function main() {
  if (!process.env.JWT_SECRET || process.env.JWT_SECRET.length < 32) {
    throw new Error('Set JWT_SECRET to a random string of at least 32 characters.');
  }
  const store = process.env.DATABASE_URL ? await PgBillingStore.connect(process.env.DATABASE_URL) : new MemoryBillingStore();
  if (!process.env.DATABASE_URL) console.warn('No DATABASE_URL: using the in-memory store. Nothing is kept.');
  const app = await NestFactory.create(buildModule({ store }));
  await app.listen(Number(process.env.PORT) || 3000);
}
main();
