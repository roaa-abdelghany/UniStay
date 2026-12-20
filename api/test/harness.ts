import { MemoryBillingStore } from '../src/billing/memory.store';
import { MemoryDb } from '../src/common/memory.db';
import { MemoryIdentityStore, MemoryLimiter } from '../src/identity/memory.identity';
import { AuthService } from '../src/identity/auth.service';
import { ListingsService } from '../src/listings/listings.service';
import { MemoryListingStore } from '../src/listings/memory.listings';
import { BillingService } from '../src/billing/billing.service';
import { Doc } from '../src/billing/store';
import { createPaymob } from '../src/payments/paymob';

// eslint-disable-next-line @typescript-eslint/no-require-imports
const { startFakePaymob, callback, CONFIG } = require('../../functions/test/fake-paymob');

export const DAY = 86400000;
export const NOW = Date.UTC(2026, 11, 20, 10);
export { callback, CONFIG };

export const flat = (landlordId: string, over: Doc = {}) => ({ landlordId, title: 'Flat', createdAt: NOW, ...over });

export const CATALOG = {
  items: [
    { id: 'boost7', kind: 'boost', nameEn: 'Boost 7 days', nameAr: 'تمييز', priceEgp: 200, periodDays: 7 },
    { id: 'pro', kind: 'plan', nameEn: 'Pro', nameAr: 'برو', priceEgp: 500, periodDays: 30, listingSlots: 5, photoLimit: 20, videoAllowed: true },
    { id: 'gratis', kind: 'boost', nameEn: 'Gratis', priceEgp: 0, periodDays: 1 },
  ],
  freeTier: { enabled: true, freeListings: 1 },
  offers: [],
  payment: { walletNumber: '0100', onlineEnabled: true },
};

/** A service on the memory store, a clock the test moves, the notices it sent, and a fake Paymob gateway. */
export async function makeWorld({ withGateway = true, saveCatalog = true } = {}) {
  const db = new MemoryDb();
  const store = new MemoryBillingStore(db);
  const identity = new MemoryIdentityStore(db);
  const clock = { now: NOW };
  const notices: Doc[] = [];
  const gateway = withGateway ? await startFakePaymob() : null;
  let provider: any = gateway ? createPaymob({ config: { ...CONFIG, baseUrl: gateway.baseUrl } }) : null;
  const providers = { get: (name: string) => (name === 'paymob' ? provider : null) };
  const service = new BillingService(store, { tell: async (n) => void notices.push(n) }, () => clock.now, providers, identity);
  store.admins.add('admin');
  for (const id of ['owner', 'other']) store.users.set(id, { id, role: 'landlord', name: 'Omar Hassan', email: `${id}@example.test`, phone: '0100', suspended: false });
  store.users.set('student', { id: 'student', role: 'student', name: 's', email: 's@example.test', phone: '', suspended: false });
  store.listings.set('p1', flat('owner'));
  store.listings.set('p2', flat('other'));
  if (saveCatalog) await service.setCatalog('admin', CATALOG);
  const listingStore = new MemoryListingStore(db);
  const listings = new ListingsService(listingStore, identity, () => clock.now, service);
  const auth = new AuthService(identity, new MemoryLimiter(), () => clock.now, 'x'.repeat(40));
  return {
    listings, listingStore, auth, db, store, identity, service, clock, notices, gateway, providers,
    setProvider: (p: any) => { provider = p; },
    close: async () => { await gateway?.close(); },
    send: (over: Doc, secret?: string) => {
      const c = callback(over, secret);
      return service.handleWebhook(provider, { hmac: c.query.hmac, body: c.body });
    },
  };
}
