import { Inject, Injectable } from '@nestjs/common';
import { HttpsError } from '../common/errors';
import { PaymentProvider } from '../payments/provider';
import * as b from './rules';
import { IDENTITY, IdentityStore } from '../identity/store';
import { BILLING_STORE, BillingStore, BillingTx, CLOCK, Doc, NOTIFIER, Notifier, PROVIDERS } from './store';

// The billing rules of functions/lib/billing-calls.js and payments-calls.js on the storage port. The same words,
// the same checks, the same order of steps. The PostgreSQL store also owns listings, billing upkeep,
// and receipt metadata; private receipt bytes are stored by the private-files service.

const OPEN = ['pending_payment', 'awaiting_review'];
const MAX_OPEN_ORDERS = 5;
const RECEIPT_KEEP_MS = 90 * b.DAY;
const NOTICE_DAYS = [7, 1];
const CLAIM_MS = 5 * 60 * 1000;
const REPORT_DAYS = 90;
const REPORT_LIMIT = 500;

const denied = (m = 'Not allowed.') => new HttpsError('permission-denied', m);
const invalid = (m: string) => new HttpsError('invalid-argument', m);
const precondition = (m: string) => new HttpsError('failed-precondition', m);
const isDocId = (v: unknown): v is string => typeof v === 'string' && /^[A-Za-z0-9_-]{1,128}$/.test(v);

export interface Providers {
  checkoutEnabled: boolean;
  get(name: string): PaymentProvider | null;
}

@Injectable()
export class BillingService {
  constructor(
    @Inject(BILLING_STORE) private readonly store: BillingStore,
    @Inject(NOTIFIER) private readonly notifier: Notifier,
    @Inject(CLOCK) private readonly now: () => number,
    @Inject(PROVIDERS) private readonly providers: Providers,
    @Inject(IDENTITY) private readonly identity: IdentityStore,
  ) {}

  // ---- who is asking ----

  private async requireUser(uid?: string) {
    if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.');
  }

  private async requireAdmin(uid?: string) {
    await this.requireUser(uid);
    if (!(await this.identity.isAdmin(uid!))) throw denied('Only administrators can do this.');
  }

  private async requireLandlord(uid?: string) {
    await this.requireUser(uid);
    const user = await this.identity.user(uid!);
    if (user?.role !== 'landlord') throw denied('Only landlords can buy.');
    if (user.suspended) throw denied('This account is suspended.');
    return user;
  }

  // ---- the catalog ----

  async catalog(): Promise<Doc> {
    const stored = await this.store.catalog();
    return stored ? { ...b.EMPTY_CATALOG, ...stored } : { ...b.EMPTY_CATALOG };
  }

  async setCatalog(uid: string | undefined, data: unknown) {
    await this.requireAdmin(uid);
    const clean = b.validateCatalog(data);
    await this.store.saveCatalog(clean);
    const t = this.now();
    await this.store.tx((tx) => tx.log({ adminId: uid!, action: 'catalog_saved', targetId: 'config', summary: `${clean.items.length} items, ${clean.offers.length} offers`, at: t }));
    return { items: clean.items.length, offers: clean.offers.length };
  }

  // ---- buying ----

  async createOrder(uid: string | undefined, data: Doc) {
    await this.requireLandlord(uid);
    const itemId = data?.itemId;
    if (typeof itemId !== 'string') throw invalid('Choose what to buy.');
    const catalog = await this.catalog();
    const item = b.findItem(catalog, itemId);
    if (!item) throw new HttpsError('not-found', 'This is not for sale.');
    let propertyId = '';
    if (item.kind === 'boost') {
      propertyId = data?.propertyId;
      if (!isDocId(propertyId)) throw invalid('Choose the listing to boost.');
      const listing = await this.store.listing(propertyId);
      if (!listing || listing.landlordId !== uid) throw denied('Choose one of your own listings.');
      if (listing.hidden === true || listing.paused === true) {
        throw precondition('This listing is not shown to students, so it cannot be boosted.');
      }
    }
    const t = this.now();
    const open = await this.store.ordersOf(uid!, OPEN);
    const same = open.find((o) => o.itemId === itemId && (o.propertyId || '') === propertyId);
    if (same) return summary(same.id, same);
    if (open.length >= MAX_OPEN_ORDERS) throw new HttpsError('resource-exhausted', 'Finish or cancel your open orders first.');
    const price = b.priceItem(item, catalog.offers, t);
    const order: Doc = {
      landlordId: uid, itemId, itemKind: item.kind, itemNameEn: item.nameEn, itemNameAr: item.nameAr,
      propertyId, periodDays: item.periodDays, listingSlots: item.listingSlots, photoLimit: item.photoLimit,
      videoAllowed: item.videoAllowed, ...price, currency: 'EGP',
      status: 'pending_payment', provider: price.finalPrice === 0 ? 'free' : 'manual',
      receiptPath: '', receiptNo: '', createdAt: t, updatedAt: t,
    };
    const id = await this.store.createOrder(order);
    if (price.finalPrice === 0) {
      const settled = await this.settle(id, { now: t, by: 'system', provider: 'free' });
      await this.afterPaid(settled);
      return summary(id, settled.order);
    }
    return summary(id, order);
  }

  async attachReceipt(uid: string | undefined, data: Doc) {
    await this.requireLandlord(uid);
    const { orderId, receiptPath } = data || {};
    if (!isDocId(orderId)) throw invalid('Name the order.');
    if (typeof receiptPath !== 'string' || receiptPath.length > 300 || receiptPath.includes('..')
      || !new RegExp(`^receipts/${uid}/[A-Za-z0-9._-]{1,120}$`).test(receiptPath)) {
      throw invalid('Upload the receipt picture first.');
    }
    const t = this.now();
    await this.store.tx(async (tx) => {
      const order = await tx.order(orderId);
      if (!order || order.landlordId !== uid) throw denied('Not your order.');
      if (!OPEN.includes(order.status)) throw precondition(`The order is ${order.status}.`);
      await tx.putOrder(orderId, { receiptPath, status: 'awaiting_review', receiptAt: t, updatedAt: t });
    });
    return { status: 'awaiting_review' };
  }

  async receiptUploadOwner(uid: string | undefined, orderId: string, emailVerified: boolean) {
    if (!emailVerified) throw denied('Verify your email address first.');
    const user = await this.requireLandlord(uid);
    if (!isDocId(orderId)) throw invalid('Name the order.');
    const order = await this.store.order(orderId);
    if (!order || order.landlordId !== uid) throw denied('Not your order.');
    if (!OPEN.includes(order.status)) throw precondition(`The order is ${order.status}.`);
    return { ownerId: uid!, role: user.role };
  }

  async receiptForAdmin(uid: string | undefined, path: string) {
    await this.requireAdmin(uid);
    if (typeof path !== 'string' || !/^receipts\/[A-Za-z0-9_-]{1,128}\/[A-Za-z0-9._-]{1,120}$/.test(path)) {
      throw invalid('Choose a receipt.');
    }
    const order = await this.store.orderByReceiptPath(path);
    if (!order || order.receiptPath !== path) throw new HttpsError('not-found', 'No such receipt.');
    return order;
  }

  async cancelOrder(uid: string | undefined, data: Doc) {
    await this.requireUser(uid);
    const orderId = data?.orderId;
    if (!isDocId(orderId)) throw invalid('Name the order.');
    await this.store.tx(async (tx) => {
      const order = await tx.order(orderId);
      if (!order || order.landlordId !== uid) throw denied('Not your order.');
      if (!b.canMove(order.status, 'cancelled')) throw precondition(`The order is ${order.status}.`);
      await tx.putOrder(orderId, { status: 'cancelled', updatedAt: this.now() });
    });
    return { status: 'cancelled' };
  }

  async reviewOrder(uid: string | undefined, data: Doc) {
    await this.requireAdmin(uid);
    const { orderId, decision } = data || {};
    if (!isDocId(orderId)) throw invalid('Name the order.');
    const t = this.now();
    if (decision === 'approve') {
      const settled = await this.settle(orderId, {
        now: t, by: uid!, log: { adminId: uid!, action: 'order_approved', targetId: orderId, summary: 'Approved order' },
      });
      await this.afterPaid(settled);
      return { status: 'paid', receiptNo: settled.order.receiptNo };
    }
    if (decision !== 'reject') throw invalid('Approve or reject.');
    const reason = typeof data.reason === 'string' ? data.reason.trim() : '';
    if (reason.length < 3 || reason.length > 300) throw invalid('Give a reason of 3 to 300 characters.');
    const order = await this.store.tx(async (tx) => {
      const o = await tx.order(orderId);
      if (!o) throw new HttpsError('not-found', 'No such order.');
      if (!b.canMove(o.status, 'rejected')) throw precondition(`The order is ${o.status}.`);
      await tx.putOrder(orderId, {
        status: 'rejected', updatedAt: t, decision: { by: uid, at: t, result: 'rejected', reason },
        receiptDeleteAt: o.receiptPath ? t + RECEIPT_KEEP_MS : 0,
      });
      await tx.log({ adminId: uid!, action: 'order_rejected', targetId: orderId, summary: `Rejected: ${reason}`, at: t });
      return o;
    });
    await this.notifier.tell({ uid: order.landlordId, eventId: `order-rejected-${orderId}`, code: 'order_rejected', args: { item: order.itemNameEn, reason } });
    return { status: 'rejected' };
  }

  async grant(uid: string | undefined, data: Doc) {
    await this.requireAdmin(uid);
    const { landlordId, itemId, propertyId } = data || {};
    const note = typeof data?.note === 'string' ? data.note.trim() : '';
    if (!isDocId(landlordId) || typeof itemId !== 'string') throw invalid('Name the landlord and the item.');
    if (note.length < 3 || note.length > 200) throw invalid('Give a note of 3 to 200 characters.');
    const catalog = await this.catalog();
    const item = b.findItem(catalog, itemId);
    if (!item) throw new HttpsError('not-found', 'This is not for sale.');
    const profile = await this.identity.user(landlordId);
    if (profile?.role !== 'landlord') throw invalid('That account is not a landlord.');
    if (item.kind === 'boost' && !isDocId(propertyId)) throw invalid('Choose the listing to boost.');
    const t = this.now();
    const id = await this.store.createOrder({
      landlordId, itemId, itemKind: item.kind, itemNameEn: item.nameEn, itemNameAr: item.nameAr,
      propertyId: item.kind === 'boost' ? propertyId : '', periodDays: item.periodDays,
      listingSlots: item.listingSlots, photoLimit: item.photoLimit, videoAllowed: item.videoAllowed,
      listPrice: item.priceEgp, offerId: '', offerLabelEn: '', offerLabelAr: '', finalPrice: 0, currency: 'EGP',
      status: 'pending_payment', provider: 'gift', note, receiptPath: '', receiptNo: '', createdAt: t, updatedAt: t,
    });
    const settled = await this.settle(id, {
      now: t, by: uid!, provider: 'gift',
      log: { adminId: uid!, action: 'entitlement_granted', targetId: id, summary: `Gift ${itemId} to ${landlordId}: ${note}` },
    });
    await this.afterPaid(settled);
    return { orderId: id, receiptNo: settled.order.receiptNo };
  }

  // ---- lists ----

  async myOrders(uid: string | undefined) {
    await this.requireUser(uid);
    return this.store.ordersOf(uid!);
  }

  /** The landlord's own plan record (empty when they never bought). */
  async myBilling(uid: string | undefined) {
    await this.requireUser(uid);
    return this.store.tx(async (tx) => (await tx.billing(uid!)) ?? {});
  }

  async allOrders(uid: string | undefined, status?: string) {
    await this.requireAdmin(uid);
    return this.store.ordersByStatus(status || null, 200);
  }

  // ---- settling ----

  /** Settles an order as paid in one unit of work. Settling an order already paid changes nothing. */
  async settle(orderId: string, { now, by, provider, log }: { now: number; by: string; provider?: string; log?: { adminId: string; action: string; targetId: string; summary: string } }): Promise<{ order: Doc; already: boolean }> {
    return this.store.tx(async (tx: BillingTx) => {
      const order = await tx.order(orderId);
      if (!order) throw new HttpsError('not-found', 'No such order.');
      if (order.status === 'paid') return { order: { id: orderId, ...order }, already: true };
      if (!b.canMove(order.status, 'paid')) throw precondition(`The order is ${order.status}.`);
      const billing = await tx.billing(order.landlordId);
      const property = order.propertyId ? await tx.listing(order.propertyId) : null;
      if (order.itemKind === 'boost' && (!property || property.landlordId !== order.landlordId)) {
        throw precondition('The listing is gone.');
      }
      const n = await tx.nextReceiptNumber();
      const receiptNo = `UNI-${new Date(now).getUTCFullYear()}-${String(n).padStart(6, '0')}`;
      if (order.itemKind === 'plan') {
        await tx.putBilling(order.landlordId, b.afterPlanPaid(billing ?? {}, order, now));
      } else {
        const until = b.boostEnd(Number(property!.featuredUntil) || 0, order.periodDays, now);
        await tx.patchListing(order.propertyId, { featured: true, featuredUntil: until });
        await tx.putPromotion(orderId, { propertyId: order.propertyId, landlordId: order.landlordId, orderId, startsAt: now, endsAt: until, status: 'active' });
      }
      const patch = {
        status: 'paid', receiptNo, paidAt: now, updatedAt: now, provider: provider || order.provider,
        decision: { by: by || '', at: now, result: 'paid' },
        receiptDeleteAt: order.receiptPath ? now + RECEIPT_KEEP_MS : 0,
      };
      await tx.putOrder(orderId, patch);
      if (log) await tx.log({ ...log, at: now });
      return { order: { id: orderId, ...order, ...patch }, already: false };
    });
  }

  private async afterPaid(settled: { order: Doc; already: boolean }) {
    if (settled.already) return;
    const o = settled.order;
    await this.notifier.tell({ uid: o.landlordId, eventId: `order-paid-${o.id}`, code: 'order_paid', args: { item: o.itemNameEn, receipt: o.receiptNo } });
    // A bigger plan lets listings that were paused for lack of room come back.
    if (o.itemKind === 'plan') await this.reconcileSlots(o.landlordId);
  }

  // ---- listings against the plan ----

  /**
   * Brings a landlord's listings in line with what the plan allows. Over the allowance: a notice and 7 days, then the
   * newest extras are paused (never deleted); `immediate` pauses at once (a listing made over the allowance). Room
   * again: the paused ones come back, oldest first.
   */
  async reconcileSlots(uid: string, { now = this.now(), immediate = false, catalog }: { now?: number; immediate?: boolean; catalog?: Doc } = {}) {
    const cat = catalog ?? (await this.catalog());
    const out = { paused: 0, resumed: 0, noticeSent: false };
    let notice: { code: string; id: string; args: Record<string, string> } | null = null;
    await this.store.tx(async (tx) => {
      const billing = (await tx.billing(uid)) ?? {};
      const listings = (await tx.listingsOf(uid)).map((l) => ({
        id: l.id as string, createdAt: Number(l.createdAt) || 0, paused: l.paused === true, reason: l.pausedReason as string | undefined,
      }));
      const allowed = b.allowedListings(cat as any, billing, now);
      const extras = b.extrasOf(listings, allowed);
      if (extras.length === 0) {
        const back = b.roomFor(listings.filter((l) => l.reason === 'slots' || !l.paused), allowed).filter((l: any) => l.reason === 'slots');
        for (const l of back) await tx.patchListing(l.id, { paused: false }, ['pausedReason']);
        out.resumed = back.length;
        if (billing.graceUntil) await tx.putBilling(uid, { graceUntil: 0 });
        return;
      }
      const due = immediate || (billing.graceUntil && billing.graceUntil <= now);
      if (due) {
        for (const l of extras) await tx.patchListing(l.id, { paused: true, pausedReason: 'slots' });
        await tx.putBilling(uid, { graceUntil: 0 });
        out.paused = extras.length;
        notice = { code: 'listings_paused', id: `paused-${uid}-${now}`, args: { count: String(extras.length) } };
      } else if (!billing.graceUntil) {
        await tx.putBilling(uid, { graceUntil: now + b.GRACE_DAYS * b.DAY });
        out.noticeSent = true;
        notice = { code: 'listings_over_limit', id: `over-${uid}-${now}`, args: { count: String(extras.length), days: String(b.GRACE_DAYS) } };
      }
    });
    const n = notice as { code: string; id: string; args: Record<string, string> } | null;
    if (n) await this.notifier.tell({ uid, eventId: n.id, code: n.code, args: n.args });
    return out;
  }

  /**
   * The daily job: ends boosts, sends plan notices at 7 and 1 days, brings listings in line with the allowance and
   * removes old receipt pictures. Safe to run again at any time (and by more than one process: every step is a
   * no-op the second time, and notices carry an event id the notifier de-duplicates).
   */
  async dailyUpkeep(uid: string | undefined, deleteFile?: (path: string) => Promise<void>) {
    if (uid !== undefined) await this.requireAdmin(uid);
    return this.runUpkeep(deleteFile);
  }

  async runUpkeep(deleteFile?: (path: string) => Promise<void>) {
    const t = this.now();
    const done = { boostsEnded: 0, notices: 0, landlordsChecked: 0, receiptsRemoved: 0 };
    const catalog = await this.catalog();

    for (;;) {
      const ids = await this.store.endedBoosts(t, 400);
      if (ids.length === 0) break;
      await this.store.tx(async (tx) => {
        for (const id of ids) await tx.patchListing(id, { featured: false }, ['featuredUntil']);
      });
      done.boostsEnded += ids.length;
    }
    await this.store.endPromotions(t);

    const touched = new Set<string>();
    for (const bill of await this.store.billingsEndingBefore(t + NOTICE_DAYS[0] * b.DAY)) {
      const uid = bill.landlordId as string;
      touched.add(uid);
      const end = Number(bill.planEndsAt);
      if (end <= t) continue;
      const left = Math.ceil((end - t) / b.DAY);
      const sent = Number(bill.planNoticeSent) || 0;
      const step = left <= NOTICE_DAYS[1] ? NOTICE_DAYS[1] : NOTICE_DAYS[0];
      if (sent === 0 || sent > step) {
        await this.store.tx((tx) => tx.putBilling(uid, { planNoticeSent: step }));
        await this.notifier.tell({ uid, eventId: `plan-expiring-${uid}-${end}-${step}`, code: 'plan_expiring', args: { plan: bill.planName || '', days: String(step) } });
        done.notices += 1;
      }
    }
    if (catalog.freeTier.enabled) for (const id of await this.store.landlordsWithListings()) touched.add(id);
    for (const uid of touched) {
      await this.reconcileSlots(uid, { now: t, catalog });
      done.landlordsChecked += 1;
    }

    if (deleteFile) {
      for (const o of await this.store.receiptsDue(t, 400)) {
        await deleteFile(o.receiptPath);
        await this.store.tx((tx) => tx.putOrder(o.id, { receiptPath: '', receiptDeleteAt: 0 }));
        done.receiptsRemoved += 1;
      }
    }
    return done;
  }

  // ---- online payment ----

  async startOnlinePayment(uid: string | undefined, data: Doc) {
    await this.requireUser(uid);
    const orderId = data?.orderId;
    if (!isDocId(orderId)) throw invalid('Name the order.');
    const order = await this.store.order(orderId);
    if (!order || order.landlordId !== uid) throw denied('Not your order.');
    if (order.status !== 'pending_payment') throw precondition(`The order is ${order.status}.`);
    if (!(order.finalPrice > 0)) throw precondition('Nothing to pay.');
    const catalog = await this.catalog();
    const provider = this.providers.get('paymob');
    if (!this.providers.checkoutEnabled || !catalog.payment.onlineEnabled || !provider) {
      throw precondition('Paying online is not available. Use a transfer and upload the receipt.');
    }
    const profile = await this.identity.user(uid!);
    let checkout;
    try {
      checkout = await provider.createCheckout(
        { id: orderId, finalPrice: order.finalPrice },
        { name: profile?.name, email: profile?.email, phone: profile?.phone },
      );
    } catch (e: any) {
      console.error('checkout failed', e?.status ?? '', e?.message);
      throw new HttpsError('unavailable', 'The payment service did not answer. Try again, or pay by transfer.');
    }
    const t = this.now();
    await this.store.tx((tx) => tx.putOrder(orderId, { provider: 'paymob', providerRef: checkout.providerRef, checkoutAt: t, updatedAt: t }));
    return { url: checkout.url };
  }

  /** The provider's callback: { status, body } for the HTTP reply. A thrown error means "try again later". */
  async handleWebhook(provider: PaymentProvider, { hmac, body }: { hmac: string; body: any }) {
    const checked = provider.verifyWebhook({ hmac, body });
    if (!checked.valid) return { status: 401, body: 'bad signature' };
    const e = checked.event;
    if (!e.transactionId || e.transactionId === 'undefined') return { status: 400, body: 'no transaction' };
    const t = this.now();
    const isRefund = e.refunded || e.parent;
    const payId = `paymob-${e.transactionId}${isRefund ? '-refund' : ''}`;
    const first = await this.store.createPayment(payId, {
      provider: 'paymob', transactionId: e.transactionId, orderId: e.orderId, providerOrder: e.providerOrder,
      amountCents: e.amountCents, currency: e.currency, success: e.success || (isRefund && !e.voided), refund: isRefund,
      receivedAt: t, flag: '',
    });
    if (!first || isRefund || !e.success) return { status: 200, body: 'ok' };

    const flag = (why: string) => this.store.patchPayment(payId, { flag: why });
    const order = isDocId(e.orderId) ? await this.store.order(e.orderId) : null;
    if (!order) await flag('unknown_order');
    else if (e.currency !== 'EGP' || e.amountCents !== order.finalPrice * 100) await flag('amount_mismatch');
    else if (order.providerRef && order.providerRef !== e.providerOrder) await flag('provider_order_mismatch');
    else if (order.status === 'paid') await flag('already_paid');
    else if (!OPEN.includes(order.status)) await flag(`order_${order.status}`);
    else {
      try {
        const settled = await this.settle(e.orderId, {
          now: t, by: 'paymob', provider: 'paymob',
          log: { adminId: 'paymob', action: 'order_paid_online', targetId: e.orderId, summary: `Paid online, transaction ${e.transactionId}` },
        });
        await this.afterPaid(settled);
        await this.store.patchPayment(payId, { applied: true });
      } catch (err) {
        if (err instanceof HttpsError) await flag('not_applied'); else throw err;
      }
    }
    return { status: 200, body: 'ok' };
  }

  async refundOrder(uid: string | undefined, data: Doc) {
    await this.requireAdmin(uid);
    const { orderId } = data || {};
    const reason = typeof data?.reason === 'string' ? data.reason.trim() : '';
    if (!isDocId(orderId)) throw invalid('Name the order.');
    if (reason.length < 3 || reason.length > 300) throw invalid('Give a reason of 3 to 300 characters.');
    const t = this.now();

    // Claim the refund so two clicks (or two admins) cannot both send money back.
    const order = await this.store.tx(async (tx) => {
      const o = await tx.order(orderId);
      if (!o) throw new HttpsError('not-found', 'No such order.');
      if (!b.canMove(o.status, 'refunded')) throw precondition(`The order is ${o.status}.`);
      if (!(o.finalPrice > 0)) throw precondition('Nothing was paid for this order.');
      const claimed = Number(o.refundClaimAt) || 0;
      if (claimed && t - claimed < CLAIM_MS) throw new HttpsError('aborted', 'A refund of this order is already being made.');
      await tx.putOrder(orderId, { refundClaimAt: t });
      return o;
    });

    let refundRef = '';
    try {
      if (order.provider === 'paymob') {
        const provider = this.providers.get('paymob');
        if (!provider) throw precondition('Paymob is not set up, so it cannot send the money back.');
        const payment = (await this.store.paymentsOf(orderId)).find((p) => p.success && !p.refund);
        if (!payment) throw precondition('No successful payment is recorded for this order.');
        refundRef = (await provider.refund(payment.transactionId, order.finalPrice)).refundId;
      }
    } catch (err: any) {
      await this.store.tx((tx) => tx.putOrder(orderId, { refundClaimAt: 0 }));
      if (err instanceof HttpsError) throw err;
      console.error('refund failed', err?.status ?? '', err?.message);
      throw new HttpsError('unavailable', 'The payment service did not accept the refund. Nothing was changed.');
    }

    await this.store.tx(async (tx) => {
      const billing = await tx.billing(order.landlordId);
      const property = order.propertyId ? await tx.listing(order.propertyId) : null;
      if (order.itemKind === 'plan' && billing && billing.planId === order.itemId) {
        await tx.putBilling(order.landlordId, { planEndsAt: (b.afterRefund(order, billing, t) as any).planEndsAt, planNoticeSent: 0 });
      } else if (order.itemKind === 'boost' && property) {
        const until: number = (b.afterRefund(order, property, t) as any).featuredUntil;
        if (until <= t) await tx.patchListing(order.propertyId, { featured: false }, ['featuredUntil']);
        else await tx.patchListing(order.propertyId, { featuredUntil: until });
        await tx.putPromotion(orderId, { status: 'refunded', endsAt: Math.min(until, t) });
      }
      await tx.putOrder(orderId, { status: 'refunded', updatedAt: t, refundClaimAt: 0, refund: { by: uid, at: t, reason, providerRef: refundRef } });
      await tx.log({ adminId: uid!, action: 'order_refunded', targetId: orderId, summary: `Refunded ${order.finalPrice} EGP: ${reason}`, at: t });
    });
    if (order.itemKind === 'plan') await this.reconcileSlots(order.landlordId, { now: t });
    await this.notifier.tell({ uid: order.landlordId, eventId: `order-refunded-${orderId}`, code: 'order_refunded', args: { item: order.itemNameEn, amount: String(order.finalPrice) } });
    return { status: 'refunded', manual: order.provider !== 'paymob' };
  }

  async paymentReport(uid: string | undefined, data: Doc) {
    await this.requireAdmin(uid);
    const days = Math.min(REPORT_DAYS, Math.max(1, Math.floor(Number(data?.days) || 30)));
    const since = this.now() - days * b.DAY;
    const [orders, payments] = await Promise.all([this.store.ordersSince(since, REPORT_LIMIT), this.store.paymentsSince(since, REPORT_LIMIT)]);
    const online = orders.filter((o) => o.provider === 'paymob');
    const report = b.reconcile(online, payments);
    return {
      days, orders: online.length, payments: payments.length, ...report,
      flagged: payments.filter((p) => p.flag).map((p) => ({ orderId: p.orderId, transactionId: p.transactionId, flag: p.flag, amountEgp: p.amountCents / 100 })),
      truncated: orders.length >= REPORT_LIMIT || payments.length >= REPORT_LIMIT,
    };
  }
}

const summary = (id: string, o: Doc) => ({ orderId: id, status: o.status, listPrice: o.listPrice, finalPrice: o.finalPrice, offerId: o.offerId || '' });
