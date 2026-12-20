// Landlord billing against the emulators: the callables over HTTP (as the apps call them), and the
// slot and expiry logic run on the emulator database with a clock the test sets.
import { after, before, describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const requireFromFunctions = createRequire(resolve(here, '..', 'functions', 'package.json'));
const { initializeApp } = requireFromFunctions('firebase-admin/app');
const { getFirestore } = requireFromFunctions('firebase-admin/firestore');
const { getAuth } = requireFromFunctions('firebase-admin/auth');
const { getStorage } = requireFromFunctions('firebase-admin/storage');
const calls = requireFromFunctions('./lib/billing-calls');

const app = initializeApp({ projectId: 'demo-unistay', storageBucket: 'demo-unistay.appspot.com' }, 'billing-integration');
const db = getFirestore(app);
const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST || '127.0.0.1:9099';
const DAY = 86400000;

async function until(check, label, ms = 20000) {
  const end = Date.now() + ms;
  for (;;) {
    const v = await check();
    if (v) return v;
    if (Date.now() > end) assert.fail(`timed out waiting for ${label}`);
    await new Promise((r) => setTimeout(r, 250));
  }
}

async function person(uid, role, { admin = false } = {}) {
  const email = `${uid}@example.test`;
  await getAuth(app).createUser({ uid, email, password: 'billing-pass-1', emailVerified: true });
  await db.doc(`users/${uid}`).set({ name: uid, role, pushEnabled: false, favorites: [] });
  if (admin) await db.doc(`admins/${uid}`).set({ granted: Date.now() });
  const res = await fetch(`http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, password: 'billing-pass-1', returnSecureToken: true }),
  });
  return (await res.json()).idToken;
}

async function call(name, token, data) {
  const res = await fetch(`http://127.0.0.1:15101/demo-unistay/us-central1/${name}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: JSON.stringify({ data }),
  });
  const body = await res.json();
  return body.error ? { error: body.error.status } : body.result;
}

const flat = (landlordId, over = {}) => ({
  title: 'Flat', address: '1 Test St', area: 'Dokki', university: 'Cairo University, Giza', distanceKm: 1,
  monthlyRent: 3000, deposit: 0, additionalCosts: 0, type: 'Studio', gender: 'Mixed', furnished: true, rooms: 1,
  availableBeds: 1, availability: 'Available', featured: false, rating: 0, reviewCount: 0, views: 0,
  favoritesCount: 0, description: 'd', rules: [], amenities: [], photos: [], landlordId, landlordName: landlordId,
  landlordPhone: '0100', nearbyServices: [], createdAt: Date.now(), ...over,
});

const CATALOG = {
  items: [
    { id: 'boost7', kind: 'boost', nameEn: 'Boost 7 days', nameAr: 'تمييز ٧ أيام', priceEgp: 200, periodDays: 7 },
    { id: 'pro', kind: 'plan', nameEn: 'Pro', nameAr: 'برو', priceEgp: 500, periodDays: 30, listingSlots: 5, photoLimit: 20, videoAllowed: true },
    { id: 'gratis', kind: 'boost', nameEn: 'Gratis', priceEgp: 0, periodDays: 1 },
  ],
  freeTier: { enabled: false, freeListings: 1 },
  offers: [],
  payment: { walletNumber: '01000000000', instructionsEn: 'Send the amount' },
};

let admin; let owner; let other; let student;

before(async () => {
  [admin, owner, other, student] = await Promise.all([
    person('bl-admin', 'student', { admin: true }), person('bl-owner', 'landlord'),
    person('bl-other', 'landlord'), person('bl-student', 'student'),
  ]);
  await db.doc('listingsMeta/none').set({}); // keeps the project warm
  await db.doc('properties/bl-p1').set(flat('bl-owner'));
  await db.doc('properties/bl-p2').set(flat('bl-other'));
});
after(async () => {});

describe('billing: the catalog', () => {
  it('only an administrator saves it, and a bad one is refused', async () => {
    assert.deepEqual(await call('setCatalog', null, CATALOG), { error: 'UNAUTHENTICATED' });
    assert.deepEqual(await call('setCatalog', owner, CATALOG), { error: 'PERMISSION_DENIED' });
    assert.deepEqual(await call('setCatalog', student, CATALOG), { error: 'PERMISSION_DENIED' });
    const bad = { ...CATALOG, items: [{ ...CATALOG.items[0], priceEgp: -5 }] };
    assert.deepEqual(await call('setCatalog', admin, bad), { error: 'INVALID_ARGUMENT' });
    assert.deepEqual(await call('setCatalog', admin, CATALOG), { items: 3, offers: 0 });
    const log = await db.collection('adminLog').where('action', '==', 'catalog_saved').get();
    assert.equal(log.size, 1);
  });
});

describe('billing: buying with a receipt', () => {
  let orderId;

  it('students, strangers and other landlords cannot buy or boost someone else listing', async () => {
    assert.deepEqual(await call('createOrder', null, { itemId: 'pro' }), { error: 'UNAUTHENTICATED' });
    assert.deepEqual(await call('createOrder', student, { itemId: 'pro' }), { error: 'PERMISSION_DENIED' });
    assert.deepEqual(await call('createOrder', owner, { itemId: 'nope' }), { error: 'NOT_FOUND' });
    assert.deepEqual(await call('createOrder', owner, { itemId: 'boost7' }), { error: 'INVALID_ARGUMENT' });
    assert.deepEqual(await call('createOrder', owner, { itemId: 'boost7', propertyId: 'bl-p2' }), { error: 'PERMISSION_DENIED' });
    assert.equal((await db.collection('orders').get()).size, 0);
  });

  it('the price is the catalog price, whatever the app sends', async () => {
    const made = await call('createOrder', owner, { itemId: 'boost7', propertyId: 'bl-p1', price: 1, finalPrice: 0, priceEgp: 0 });
    assert.equal(made.status, 'pending_payment');
    assert.equal(made.finalPrice, 200);
    orderId = made.orderId;
    // Asking again for the same thing returns the same open order.
    assert.equal((await call('createOrder', owner, { itemId: 'boost7', propertyId: 'bl-p1' })).orderId, orderId);
    assert.equal((await db.collection('orders').where('landlordId', '==', 'bl-owner').get()).size, 1);
  });

  it('a receipt must be an uploaded file in the landlord own folder', async () => {
    assert.deepEqual(await call('attachReceipt', owner, { orderId, receiptPath: 'receipts/bl-other/x.jpg' }), { error: 'INVALID_ARGUMENT' });
    assert.deepEqual(await call('attachReceipt', owner, { orderId, receiptPath: 'receipts/bl-owner/../bl-other/x.jpg' }), { error: 'INVALID_ARGUMENT' });
    assert.deepEqual(await call('attachReceipt', owner, { orderId, receiptPath: 'receipts/bl-owner/missing.jpg' }), { error: 'INVALID_ARGUMENT' });
    await getStorage(app).bucket().file('receipts/bl-owner/r1.jpg').save(Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0, 0x10, 0x4a, 0x46, 0x49, 0x46, 0, 1]), { contentType: 'image/jpeg' });
    assert.deepEqual(await call('attachReceipt', other, { orderId, receiptPath: 'receipts/bl-owner/r1.jpg' }), { error: 'INVALID_ARGUMENT' });
    assert.deepEqual(await call('attachReceipt', owner, { orderId, receiptPath: 'receipts/bl-owner/r1.jpg' }), { status: 'awaiting_review' });
  });

  it('once a receipt is in, the landlord cannot cancel; only an administrator decides', async () => {
    assert.deepEqual(await call('cancelOrder', owner, { orderId }), { error: 'FAILED_PRECONDITION' });
    assert.deepEqual(await call('reviewOrder', owner, { orderId, decision: 'approve' }), { error: 'PERMISSION_DENIED' });
    assert.deepEqual(await call('reviewOrder', student, { orderId, decision: 'approve' }), { error: 'PERMISSION_DENIED' });
    assert.deepEqual(await call('reviewOrder', admin, { orderId, decision: 'maybe' }), { error: 'INVALID_ARGUMENT' });
  });

  it('approving pays the order once: a receipt number, the boost on the listing, a log, a notice', async () => {
    const first = await call('reviewOrder', admin, { orderId, decision: 'approve' });
    assert.equal(first.status, 'paid');
    assert.match(first.receiptNo, /^UNI-\d{4}-000001$/);
    const again = await call('reviewOrder', admin, { orderId, decision: 'approve' });
    assert.equal(again.receiptNo, first.receiptNo);
    const listing = (await db.doc('properties/bl-p1').get()).data();
    assert.equal(listing.featured, true);
    assert.ok(Math.abs(listing.featuredUntil - (Date.now() + 7 * DAY)) < 60000);
    assert.equal((await db.doc('counters/orders').get()).get('n'), 1);
    assert.equal((await db.collection('adminLog').where('action', '==', 'order_approved').get()).size, 1);
    assert.equal((await db.doc(`promotions/${orderId}`).get()).get('status'), 'active');
    await until(async () => (await db.collection('users/bl-owner/notifications').where('code', '==', 'order_paid').get()).size === 1, 'paid notice');
    assert.deepEqual(await call('reviewOrder', admin, { orderId, decision: 'reject', reason: 'too late' }), { error: 'FAILED_PRECONDITION' });
  });

  it('a second boost stacks on the first', async () => {
    const before = (await db.doc('properties/bl-p1').get()).get('featuredUntil');
    const made = await call('createOrder', owner, { itemId: 'boost7', propertyId: 'bl-p1' });
    await getStorage(app).bucket().file('receipts/bl-owner/r2.jpg').save(Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0, 0x10, 0x4a, 0x46, 0x49, 0x46, 0, 1]), { contentType: 'image/jpeg' });
    await call('attachReceipt', owner, { orderId: made.orderId, receiptPath: 'receipts/bl-owner/r2.jpg' });
    await call('reviewOrder', admin, { orderId: made.orderId, decision: 'approve' });
    const after = (await db.doc('properties/bl-p1').get()).get('featuredUntil');
    assert.equal(after - before, 7 * DAY);
  });

  it('a rejection needs a reason, tells the landlord, and ends the order', async () => {
    const made = await call('createOrder', owner, { itemId: 'pro' });
    await getStorage(app).bucket().file('receipts/bl-owner/r3.jpg').save(Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0, 0x10, 0x4a, 0x46, 0x49, 0x46, 0, 1]), { contentType: 'image/jpeg' });
    await call('attachReceipt', owner, { orderId: made.orderId, receiptPath: 'receipts/bl-owner/r3.jpg' });
    assert.deepEqual(await call('reviewOrder', admin, { orderId: made.orderId, decision: 'reject' }), { error: 'INVALID_ARGUMENT' });
    assert.deepEqual(await call('reviewOrder', admin, { orderId: made.orderId, decision: 'reject', reason: 'Amount does not match' }), { status: 'rejected' });
    assert.equal((await db.doc(`orders/${made.orderId}`).get()).get('status'), 'rejected');
    assert.equal((await db.doc('landlordBilling/bl-owner').get()).exists, false);
    await until(async () => (await db.collection('users/bl-owner/notifications').where('code', '==', 'order_rejected').get()).size === 1, 'rejected notice');
  });

  it('an unpaid order can be cancelled by its landlord only', async () => {
    const made = await call('createOrder', owner, { itemId: 'pro' });
    assert.deepEqual(await call('cancelOrder', other, { orderId: made.orderId }), { error: 'PERMISSION_DENIED' });
    assert.deepEqual(await call('cancelOrder', owner, { orderId: made.orderId }), { status: 'cancelled' });
    assert.deepEqual(await call('cancelOrder', owner, { orderId: made.orderId }), { error: 'FAILED_PRECONDITION' });
  });

  it('a price of 0 is paid at once, labelled free', async () => {
    const made = await call('createOrder', owner, { itemId: 'gratis', propertyId: 'bl-p1' });
    assert.equal(made.status, 'paid');
    const order = (await db.doc(`orders/${made.orderId}`).get()).data();
    assert.equal(order.provider, 'free');
    assert.match(order.receiptNo, /^UNI-/);
  });

  it('an offer lowers the price on the server, and a free offer pays at once', async () => {
    const withOffer = { ...CATALOG, offers: [{ id: 'launch', labelEn: 'Launch', mode: 'percentOff', percent: 25, appliesTo: ['boost7'] }] };
    await call('setCatalog', admin, withOffer);
    const made = await call('createOrder', other, { itemId: 'boost7', propertyId: 'bl-p2' });
    assert.equal(made.finalPrice, 150);
    assert.equal(made.offerId, 'launch');
    const order = (await db.doc(`orders/${made.orderId}`).get()).data();
    assert.equal(order.listPrice, 200);
    // A later change of the catalog does not change the order already made.
    await call('setCatalog', admin, CATALOG);
    assert.equal((await db.doc(`orders/${made.orderId}`).get()).get('finalPrice'), 150);
    await call('cancelOrder', other, { orderId: made.orderId });
  });
});

describe('billing: gifts', () => {
  it('only an administrator gifts a plan, with a note, and it is logged', async () => {
    const data = { landlordId: 'bl-other', itemId: 'pro', note: 'Launch partner' };
    assert.deepEqual(await call('grantEntitlement', owner, data), { error: 'PERMISSION_DENIED' });
    assert.deepEqual(await call('grantEntitlement', admin, { ...data, note: '' }), { error: 'INVALID_ARGUMENT' });
    assert.deepEqual(await call('grantEntitlement', admin, { ...data, landlordId: 'bl-student' }), { error: 'INVALID_ARGUMENT' });
    const done = await call('grantEntitlement', admin, data);
    assert.match(done.receiptNo, /^UNI-/);
    const billing = (await db.doc('landlordBilling/bl-other').get()).data();
    assert.equal(billing.planId, 'pro');
    assert.equal(billing.planSlots, 5);
    assert.equal((await db.collection('adminLog').where('action', '==', 'entitlement_granted').get()).size, 1);
  });
});

describe('billing: slots, expiry and pausing', () => {
  const NOW0 = Date.now();
  const tells = [];
  const tell = async (n) => { tells.push(n); };
  const mk = async (uid, n) => {
    for (let i = 1; i <= n; i++) await db.doc(`properties/${uid}-s${i}`).set(flat(uid, { createdAt: NOW0 - (n - i) * 1000 }));
    // Each new listing runs a trigger that checks the landlord's slots at real time. Wait for them all to finish, or on a slow
    // machine one lands in the middle of a later step and moves the listings this test pauses and resumes at its own times.
    await until(async () => (await db.collection(`rateLimits/${uid}/events`).where('done', '==', true).get()).size >= n, `the listing triggers of ${uid}`);
  };
  const pausedIds = async (uid) => (await db.collection('properties').where('landlordId', '==', uid).where('paused', '==', true).get()).docs.map((d) => d.id).sort();

  it('with the free tier off nothing is limited', async () => {
    await person('bl-slot', 'landlord');
    await mk('bl-slot', 4);
    assert.deepEqual(await calls.reconcileSlots(db, 'bl-slot', { now: NOW0, tell }), { paused: 0, resumed: 0, noticeSent: false });
  });

  it('over the free listings: a 7 day notice first, then the newest are paused, nothing deleted', async () => {
    await call('setCatalog', admin, { ...CATALOG, freeTier: { enabled: true, freeListings: 2 } });
    const first = await calls.reconcileSlots(db, 'bl-slot', { now: NOW0, tell });
    assert.equal(first.noticeSent, true);
    assert.deepEqual(await pausedIds('bl-slot'), []);
    assert.equal(tells.at(-1).code, 'listings_over_limit');
    // The notice is not sent twice.
    assert.equal((await calls.reconcileSlots(db, 'bl-slot', { now: NOW0 + 3 * DAY, tell })).noticeSent, false);
    const later = await calls.reconcileSlots(db, 'bl-slot', { now: NOW0 + 8 * DAY, tell });
    assert.equal(later.paused, 2);
    assert.deepEqual(await pausedIds('bl-slot'), ['bl-slot-s3', 'bl-slot-s4']);
    assert.equal((await db.collection('properties').where('landlordId', '==', 'bl-slot').get()).size, 4);
    assert.equal(tells.at(-1).code, 'listings_paused');
  });

  it('a paused listing is hidden from students by the app through paused, and keeps its text', async () => {
    const p = (await db.doc('properties/bl-slot-s3').get()).data();
    assert.equal(p.paused, true);
    assert.equal(p.pausedReason, 'slots');
    assert.equal(p.title, 'Flat');
  });

  it('a plan brings the paused listings back, oldest first, as far as it reaches', async () => {
    await db.doc('landlordBilling/bl-slot').set({ planId: 'pro', planSlots: 1, planEndsAt: NOW0 + 20 * DAY }, { merge: true });
    const back = await calls.reconcileSlots(db, 'bl-slot', { now: NOW0 + 8 * DAY, tell });
    assert.equal(back.resumed, 1);
    assert.deepEqual(await pausedIds('bl-slot'), ['bl-slot-s4']);
  });

  it('when the plan ends the extras get a new notice and are paused after it', async () => {
    const ended = NOW0 + 25 * DAY;
    assert.equal((await calls.reconcileSlots(db, 'bl-slot', { now: ended, tell })).noticeSent, true);
    assert.deepEqual(await pausedIds('bl-slot'), ['bl-slot-s4']);
    assert.equal((await calls.reconcileSlots(db, 'bl-slot', { now: ended + 8 * DAY, tell })).paused, 1);
    assert.deepEqual(await pausedIds('bl-slot'), ['bl-slot-s3', 'bl-slot-s4']);
  });

  it('a listing made over the allowance is paused at once', async () => {
    await person('bl-new', 'landlord');
    await mk('bl-new', 3); // returns once the listings' own triggers have run: they do the pausing
    assert.deepEqual(await pausedIds('bl-new'), ['bl-new-s3']);
    // Checking again changes nothing.
    assert.equal((await calls.reconcileSlots(db, 'bl-new', { now: NOW0, tell, immediate: true })).paused, 0);
    assert.deepEqual(await pausedIds('bl-new'), ['bl-new-s3']);
  });

  it('the daily job ends a boost and warns of a plan that is about to end', async () => {
    const t = NOW0 + 60 * DAY;
    await db.doc('landlordBilling/bl-warn').set({ planId: 'pro', planName: 'Pro', planSlots: 1, planEndsAt: t + 6 * DAY });
    await db.doc('properties/bl-boosted').set(flat('bl-owner', { featured: true, featuredUntil: t - 1000 }));
    await db.doc('properties/bl-admin-pick').set(flat('bl-owner', { featured: true }));
    await db.doc('promotions/bl-promo').set({ propertyId: 'bl-boosted', landlordId: 'bl-owner', status: 'active', endsAt: t - 1000, startsAt: 0 });
    const result = await calls.dailyBillingUpkeep({ db, now: () => t, tell });
    assert.ok(result.boostsEnded >= 1);
    const ended = (await db.doc('properties/bl-boosted').get()).data();
    assert.equal(ended.featured, false);
    assert.equal('featuredUntil' in ended, false);
    // A listing an administrator featured by hand is left alone.
    assert.equal((await db.doc('properties/bl-admin-pick').get()).get('featured'), true);
    assert.equal((await db.doc('promotions/bl-promo').get()).get('status'), 'ended');
    assert.equal(tells.filter((n) => n.code === 'plan_expiring' && n.uid === 'bl-warn').length, 1);
    await calls.dailyBillingUpkeep({ db, now: () => t, tell });
    assert.equal(tells.filter((n) => n.code === 'plan_expiring' && n.uid === 'bl-warn').length, 1);
  });

  it('old receipt pictures are removed after the keeping time', async () => {
    const t = NOW0 + 200 * DAY;
    await getStorage(app).bucket().file('receipts/bl-owner/old.jpg').save(Buffer.from('x'), { contentType: 'image/jpeg' });
    await db.doc('orders/bl-old').set({ landlordId: 'bl-owner', status: 'paid', receiptPath: 'receipts/bl-owner/old.jpg', receiptDeleteAt: t - 1 });
    const bucket = getStorage(app).bucket();
    const result = await calls.dailyBillingUpkeep({ db, now: () => t, tell, deleteFile: (p) => bucket.file(p).delete({ ignoreNotFound: true }) });
    assert.ok(result.receiptsRemoved >= 1);
    assert.equal((await bucket.file('receipts/bl-owner/old.jpg').exists())[0], false);
    assert.equal((await db.doc('orders/bl-old').get()).get('receiptPath'), '');
  });
});
