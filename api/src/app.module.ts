import { Controller, Get, Module } from '@nestjs/common';
import { AuthGuard, JWT_SECRET } from './auth/auth';
import { FIREBASE_VERIFIER, FirebaseVerifier } from './auth/firebase';
import { MemoryDb } from './common/memory.db';
import { AuthController } from './identity/auth.controller';
import { AuthService } from './identity/auth.service';
import { MemoryIdentityStore, MemoryLimiter } from './identity/memory.identity';
import { IDENTITY, IdentityStore, LIMITER, Limiter } from './identity/store';
import { ChatController } from './chat/chat.controller';
import { ChatService } from './chat/chat.service';
import { MemoryChatStore } from './chat/memory.chat';
import { CHAT_STORE, ChatStore } from './chat/store';
import { SupportService } from './chat/support.service';
import { AccountController } from './account/account.controller';
import { AccountService } from './account/account.service';
import { ERASER, Eraser, MemoryEraser } from './account/eraser';
import { AdminController } from './admin/admin.controller';
import { AdminService } from './admin/admin.service';
import { MarketController } from './market/market.controller';
import { MarketService } from './market/market.service';
import { MemoryMarketStore } from './market/memory.market';
import { MARKET_STORE, MarketStore } from './market/store';
import { ListingsController } from './listings/listings.controller';
import { ListingsService } from './listings/listings.service';
import { MemoryListingStore } from './listings/memory.listings';
import { LISTING_STORE, ListingStore } from './listings/store';
import { BillingController } from './billing/billing.controller';
import { BillingService } from './billing/billing.service';
import { MemoryBillingStore } from './billing/memory.store';
import { BILLING_STORE, BillingStore, CLOCK, NOTIFIER, Notifier, PROVIDERS } from './billing/store';
import { createPaymob } from './payments/paymob';

@Controller()
export class HealthController {
  @Get('health')
  health() {
    return { status: 'ok' };
  }
}

/** The providers that are set up from the environment. Paymob needs all four of its settings. */
export const providersFromEnv = (env: NodeJS.ProcessEnv, fetchImpl?: typeof fetch) => ({
  get(name: string) {
    if (name !== 'paymob') return null;
    const config = {
      apiKey: env.PAYMOB_API_KEY, hmacSecret: env.PAYMOB_HMAC_SECRET, integrationId: env.PAYMOB_INTEGRATION_ID,
      iframeId: env.PAYMOB_IFRAME_ID, baseUrl: env.PAYMOB_BASE_URL,
    };
    return config.apiKey && config.hmacSecret && config.integrationId && config.iframeId
      ? (createPaymob({ config, fetch: fetchImpl }) as any)
      : null;
  },
});

const logNotifier: Notifier = { tell: async (n) => void console.log('notice', n.code, n.uid) };

/** The module, with its parts overridable: tests pass their own store, clock and providers. */
export function buildModule(parts: {
  store?: BillingStore; market?: MarketStore; chat?: ChatStore; identity?: IdentityStore; listings?: ListingStore; limiter?: Limiter; db?: MemoryDb; eraser?: Eraser;
  firebase?: FirebaseVerifier | null; notifier?: Notifier; now?: () => number; providers?: any; secret?: string;
} = {}) {
  const db = parts.db ?? new MemoryDb();
  const billingStore = parts.store ?? new MemoryBillingStore(db);
  @Module({
    controllers: [HealthController, BillingController, AuthController, ListingsController, MarketController, ChatController, AdminController, AccountController],
    providers: [
      BillingService,
      AuthService,
      ListingsService,
      MarketService,
      ChatService,
      AdminService,
      AccountService,
      { provide: ERASER, useValue: parts.eraser ?? new MemoryEraser(db, (billingStore as Partial<MemoryBillingStore>).billings) },
      SupportService,
      { provide: CHAT_STORE, useValue: parts.chat ?? new MemoryChatStore(db) },
      { provide: MARKET_STORE, useValue: parts.market ?? new MemoryMarketStore(db) },
      AuthGuard,
      { provide: FIREBASE_VERIFIER, useValue: parts.firebase ?? null },
      { provide: IDENTITY, useValue: parts.identity ?? new MemoryIdentityStore(db) },
      { provide: LIMITER, useValue: parts.limiter ?? new MemoryLimiter() },
      { provide: LISTING_STORE, useValue: parts.listings ?? new MemoryListingStore(db) },
      { provide: BILLING_STORE, useValue: billingStore },
      { provide: NOTIFIER, useValue: parts.notifier ?? logNotifier },
      { provide: CLOCK, useValue: parts.now ?? (() => Date.now()) },
      { provide: PROVIDERS, useValue: parts.providers ?? providersFromEnv(process.env) },
      { provide: JWT_SECRET, useValue: parts.secret ?? process.env.JWT_SECRET ?? '' },
    ],
  })
  class AppModule {}
  return AppModule;
}
