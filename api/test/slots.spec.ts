import { CATALOG, DAY, NOW, flat, makeWorld } from './harness';

type World = Awaited<ReturnType<typeof makeWorld>>;
let w: World;
beforeEach(async () => {
  w = await makeWorld({ withGateway: false });
  w.db.listings.clear();
  await w.service.setCatalog('admin', { ...CATALOG, freeTier: { enabled: true, freeListings: 2 } });
});

const add = (id: string, owner: string, age: number, over: any = {}) => w.db.listings.set(id, flat(owner, { createdAt: NOW - age * DAY, ...over }));
const state = (id: string) => w.db.listings.get(id)!;

describe('slots: listings over the plan', () => {
  it('within the allowance nothing happens; over it the owner gets a notice and 7 days', async () => {
    add('a', 'owner', 3); add('b', 'owner', 2);
    expect(await w.service.reconcileSlots('owner')).toEqual({ paused: 0, resumed: 0, noticeSent: false });
    add('c', 'owner', 1);
    expect(await w.service.reconcileSlots('owner')).toMatchObject({ paused: 0, noticeSent: true });
    expect(w.db.listings.get('c')!.paused).toBeUndefined();
    expect(w.notices.at(-1)).toMatchObject({ code: 'listings_over_limit', args: { count: '1', days: '7' } });
    expect(await w.store.tx((t) => t.billing('owner'))).toMatchObject({ graceUntil: NOW + 7 * DAY });
    // asking again inside the 7 days says nothing new
    await w.service.reconcileSlots('owner');
    expect(w.notices.filter((n) => n.code === 'listings_over_limit').length).toBe(1);
  });

  it('after the 7 days the newest extras are paused, never deleted, and the owner is told', async () => {
    add('a', 'owner', 3); add('b', 'owner', 2); add('c', 'owner', 1); add('d', 'owner', 0.5);
    await w.service.reconcileSlots('owner');
    w.clock.now += 8 * DAY;
    expect(await w.service.reconcileSlots('owner')).toMatchObject({ paused: 2 });
    expect([state('a').paused, state('b').paused, state('c').paused, state('d').paused]).toEqual([undefined, undefined, true, true]);
    expect(state('c').pausedReason).toBe('slots');
    expect(w.db.listings.size).toBe(4);
    expect(w.notices.at(-1)!.code).toBe('listings_paused');
  });

  it('a listing made over the allowance is paused at once', async () => {
    add('a', 'owner', 3); add('b', 'owner', 2); add('c', 'owner', 0);
    await w.service.reconcileSlots('owner', { immediate: true });
    expect(state('c').paused).toBe(true);
    expect(state('a').paused).toBeUndefined();
  });

  it('buying a bigger plan brings the paused listings back, oldest first', async () => {
    for (let i = 0; i < 4; i++) add(`l${i}`, 'owner', 4 - i);
    await w.service.reconcileSlots('owner', { immediate: true });
    expect(w.db.listings.get('l2')!.paused).toBe(true);
    const { orderId } = await w.service.createOrder('owner', { itemId: 'pro' });
    await w.service.reviewOrder('admin', { orderId, decision: 'approve' });
    expect([...w.db.listings.values()].some((l) => l.paused)).toBe(false);
    expect('pausedReason' in state('l2')).toBe(false);
  });

  it('a listing an administrator hid is not brought back by a plan', async () => {
    add('a', 'owner', 3, { hidden: true, paused: true, pausedReason: 'moderation' });
    await w.service.reconcileSlots('owner');
    expect(state('a').paused).toBe(true);
  });

  it('with the free tier off nobody is limited and paused ones come back', async () => {
    for (let i = 0; i < 4; i++) add(`l${i}`, 'owner', 4 - i);
    await w.service.reconcileSlots('owner', { immediate: true });
    await w.service.setCatalog('admin', { ...CATALOG, freeTier: { enabled: false, freeListings: 2 } });
    await w.service.reconcileSlots('owner');
    expect([...w.db.listings.values()].some((l) => l.paused)).toBe(false);
  });

  it('refunding a plan takes the room away again (with a notice period)', async () => {
    for (let i = 0; i < 5; i++) add(`l${i}`, 'owner', 5 - i);
    const { orderId } = await w.service.createOrder('owner', { itemId: 'pro' });
    await w.service.reviewOrder('admin', { orderId, decision: 'approve' });
    await w.service.refundOrder('admin', { orderId, reason: 'Changed their mind' });
    expect(await w.store.tx((t) => t.billing('owner'))).toMatchObject({ graceUntil: NOW + 7 * DAY });
  });
});

describe('daily upkeep', () => {
  it('ends boosts that are over and leaves other featured listings alone', async () => {
    add('a', 'owner', 1, { featured: true, featuredUntil: NOW - 1000 });
    add('b', 'owner', 1, { featured: true, featuredUntil: NOW + DAY });
    add('c', 'owner', 1, { featured: true });
    expect((await w.service.runUpkeep()).boostsEnded).toBe(1);
    expect(state('a').featured).toBe(false);
    expect('featuredUntil' in state('a')).toBe(false);
    expect([state('b').featured, state('c').featured]).toEqual([true, true]);
    expect((await w.service.runUpkeep()).boostsEnded).toBe(0);
  });

  it('warns of an ending plan at 7 days and at 1 day, each once', async () => {
    const { orderId } = await w.service.createOrder('owner', { itemId: 'pro' });
    await w.service.reviewOrder('admin', { orderId, decision: 'approve' });
    w.clock.now += 24 * DAY;
    expect((await w.service.runUpkeep()).notices).toBe(1);
    expect(w.notices.at(-1)).toMatchObject({ code: 'plan_expiring', args: { days: '7' } });
    expect((await w.service.runUpkeep()).notices).toBe(0);
    w.clock.now += 5.5 * DAY;
    expect((await w.service.runUpkeep()).notices).toBe(1);
    expect(w.notices.at(-1)!.args.days).toBe('1');
    expect((await w.service.runUpkeep()).notices).toBe(0);
  });

  it('checks every landlord against the allowance while the free tier is on', async () => {
    add('a', 'owner', 3); add('b', 'owner', 2); add('c', 'owner', 1);
    expect((await w.service.runUpkeep()).landlordsChecked).toBe(1);
    expect(w.notices.at(-1)!.code).toBe('listings_over_limit');
    w.clock.now += 8 * DAY;
    await w.service.runUpkeep();
    expect(state('c').paused).toBe(true);
  });

  it('removes receipt pictures when they are due, once', async () => {
    const { orderId } = await w.service.createOrder('owner', { itemId: 'pro' });
    await w.service.attachReceipt('owner', { orderId, receiptPath: 'receipts/owner/x.jpg' });
    await w.service.reviewOrder('admin', { orderId, decision: 'approve' });
    const removed: string[] = [];
    const del = async (p: string) => void removed.push(p);
    expect((await w.service.runUpkeep(del)).receiptsRemoved).toBe(0);
    w.clock.now += 91 * DAY;
    expect((await w.service.runUpkeep(del)).receiptsRemoved).toBe(1);
    expect(removed).toEqual(['receipts/owner/x.jpg']);
    expect((await w.store.order(orderId))!.receiptPath).toBe('');
    expect((await w.service.runUpkeep(del)).receiptsRemoved).toBe(0);
  });

  it('only an administrator can start it by hand', async () => {
    await expect(w.service.dailyUpkeep('owner')).rejects.toMatchObject({ code: 'permission-denied' });
    await expect(w.service.dailyUpkeep('admin')).resolves.toMatchObject({ boostsEnded: 0 });
  });
});
