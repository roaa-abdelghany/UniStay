import { Controller, Get, Module } from '@nestjs/common';
import { AuthGuard } from './auth/auth';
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
import { VerificationController } from './verification/verification.controller';
import { VerificationService } from './verification/verification.service';
import { MemoryVerificationStore } from './verification/memory.store';
import { VERIFICATION_STORE, VerificationStore } from './verification/store';
import { MemoryPrivateFileStore } from './storage/memory.store';
import { PRIVATE_FILE_STORE, PrivateFileStore } from './storage/store';
import { OBJECT_STORAGE, PrivateObjectStorage } from './storage/object-storage';
import { PrivateFilesService, ReceiptUploadGuard, VerificationUploadGuard } from './storage/private-files.service';
import { R2ObjectStorage } from './storage/r2-object-storage';

@Controller()
export class HealthController {
  @Get('health')
  health() {
    return { status: 'ok' };
  }
}

/** Paymob needs all four credentials; checkout additionally requires explicit opt-in. */
export const providersFromEnv = (env: NodeJS.ProcessEnv, fetchImpl?: typeof fetch) => ({
  checkoutEnabled: env.PAYMOB_CHECKOUT_ENABLED === 'true',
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
  verifications?: VerificationStore; privateFiles?: PrivateFileStore; objectStorage?: PrivateObjectStorage;
  firebase?: FirebaseVerifier | null; notifier?: Notifier; now?: () => number; providers?: any;
} = {}) {
  const db = parts.db ?? new MemoryDb();
  const billingStore = parts.store ?? new MemoryBillingStore(db);
  const privateFiles = parts.privateFiles ?? new MemoryPrivateFileStore(db);
  @Module({
    controllers: [HealthController, BillingController, AuthController, ListingsController, MarketController, ChatController, AdminController, AccountController, VerificationController],
    providers: [
      BillingService,
      VerificationService,
      PrivateFilesService,
      ReceiptUploadGuard,
      VerificationUploadGuard,
      AuthService,
      ListingsService,
      MarketService,
      ChatService,
      AdminService,
      AccountService,
      { provide: ERASER, useValue: parts.eraser ?? new MemoryEraser(
        db,
        (billingStore as Partial<MemoryBillingStore>).billings,
        (billingStore as Partial<MemoryBillingStore>).orders,
      ) },
      SupportService,
      { provide: CHAT_STORE, useValue: parts.chat ?? new MemoryChatStore(db) },
      { provide: MARKET_STORE, useValue: parts.market ?? new MemoryMarketStore(db) },
      AuthGuard,
      { provide: FIREBASE_VERIFIER, useValue: parts.firebase ?? null },
      { provide: IDENTITY, useValue: parts.identity ?? new MemoryIdentityStore(db) },
      { provide: LIMITER, useValue: parts.limiter ?? new MemoryLimiter() },
      { provide: LISTING_STORE, useValue: parts.listings ?? new MemoryListingStore(db) },
      { provide: BILLING_STORE, useValue: billingStore },
      { provide: VERIFICATION_STORE, useValue: parts.verifications ?? new MemoryVerificationStore(db, privateFiles) },
      { provide: PRIVATE_FILE_STORE, useValue: privateFiles },
      { provide: OBJECT_STORAGE, useValue: parts.objectStorage ?? new R2ObjectStorage() },
      { provide: NOTIFIER, useValue: parts.notifier ?? logNotifier },
      { provide: CLOCK, useValue: parts.now ?? (() => Date.now()) },
      { provide: PROVIDERS, useValue: parts.providers ?? providersFromEnv(process.env) },
    ],
  })
  class AppModule {}
  return AppModule;
}
