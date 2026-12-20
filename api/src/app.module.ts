import { Controller, Get, Module } from '@nestjs/common';
import { AuthGuard, JWT_SECRET } from './auth/auth';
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
export function buildModule(parts: { store?: BillingStore; notifier?: Notifier; now?: () => number; providers?: any; secret?: string } = {}) {
  @Module({
    controllers: [HealthController, BillingController],
    providers: [
      BillingService,
      AuthGuard,
      { provide: BILLING_STORE, useValue: parts.store ?? new MemoryBillingStore() },
      { provide: NOTIFIER, useValue: parts.notifier ?? logNotifier },
      { provide: CLOCK, useValue: parts.now ?? (() => Date.now()) },
      { provide: PROVIDERS, useValue: parts.providers ?? providersFromEnv(process.env) },
      { provide: JWT_SECRET, useValue: parts.secret ?? process.env.JWT_SECRET ?? '' },
    ],
  })
  class AppModule {}
  return AppModule;
}
