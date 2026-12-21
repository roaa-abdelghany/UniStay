// The UniStay API tells people things by writing apiNotices/{id}; the Cloud Function relayApiNotice turns each into the
// inbox entry the apps already show. Emulators only (project demo-unistay). The last test goes through the API's own
// notifier code and needs `npm run build` in api/ first (it is skipped otherwise).
import { after, before, describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const requireFromFunctions = createRequire(resolve(here, '..', 'functions', 'package.json'));
const { initializeApp, deleteApp } = requireFromFunctions('firebase-admin/app');
const { getFirestore } = requireFromFunctions('firebase-admin/firestore');
const app = initializeApp({ projectId: 'demo-unistay' }, 'api-notices');
const db = getFirestore(app);

async function until(check, label, ms = 30000) {
  const end = Date.now() + ms;
  for (;;) {
    const value = await check();
    if (value) return value;
    if (Date.now() > end) assert.fail(`timed out waiting for ${label}`);
    await new Promise((r) => setTimeout(r, 250));
  }
}
const inbox = async (uid) => (await db.collection(`users/${uid}/notifications`).get()).docs.map((d) => ({ id: d.id, ...d.data() }));
const withCode = async (uid, code) => (await inbox(uid)).filter((n) => n.code === code);
const gone = async (id) => !(await db.doc(`apiNotices/${id}`).get()).exists;

describe('notices from the UniStay API', () => {
  before(async () => {
    await db.doc('users/an-l').set({ role: 'landlord', name: 'Omar', language: 'en', pushEnabled: false });
    await db.doc('users/an-s').set({ role: 'student', name: 'Sara', language: 'ar', pushEnabled: false });
  });
  after(() => deleteApp(app));

  it('a booking request becomes the landlord\'s visit-request notice, openable from the inbox', async () => {
    await db.doc('apiNotices/t-visit-1').set({
      uid: 'an-l', code: 'booking_request', createdAt: Date.now(),
      args: { kind: 'visit', student: 'Sara', property: 'Sunny room', date: '2026-12-25', time: '10:00 AM', bookingId: 'bk1' },
    });
    const [n] = await until(async () => { const l = await withCode('an-l', 'new_visit_request'); return l.length ? l : null; }, 'the inbox entry');
    assert.equal(n.code, 'new_visit_request');
    assert.equal(n.type, 'visit');
    assert.equal(n.bookingId, 'bk1');
    assert.match(n.body, /Sara asked to visit Sunny room on 2026-12-25 at 10:00 AM/);
    assert.equal(n.args.bookingId, undefined, 'the request id is the entry\'s bookingId, not a word to fill in');
    await until(() => gone('t-visit-1'), 'the outbox document to be removed');
  });

  it('a status change reaches the student, the same event only once', async () => {
    const doc = { uid: 'an-s', code: 'booking_status', createdAt: Date.now(), args: { property: 'Sunny room', status: 'Rejected', date: '2026-12-25', time: '10:00 AM', bookingId: 'bk1' } };
    await db.doc('apiNotices/t-status-1').set(doc);
    await until(async () => (await withCode('an-s', 'booking_status')).length === 1, 'the notice');
    await until(() => gone('t-status-1'), 'the outbox document to be removed');
    // A retry of the same event: the function derives the same notice id, so nothing is added.
    await db.doc('apiNotices/t-status-1').set(doc);
    await until(() => gone('t-status-1'), 'the retry to be handled');
    assert.equal((await withCode('an-s', 'booking_status')).length, 1);
  });

  it('a code the apps cannot show is dropped, and so is a notice for an account that no longer exists', async () => {
    await db.doc('apiNotices/t-bad-1').set({ uid: 'an-l', code: 'delete_everything', args: {} });
    await db.doc('apiNotices/t-ghost-1').set({ uid: 'nobody', code: 'order_paid', args: { item: 'Boost', receipt: 'R1' } });
    await until(() => gone('t-bad-1'), 'the unknown code to be handled');
    await until(() => gone('t-ghost-1'), 'the ghost notice to be handled');
    assert.equal((await withCode('an-l', 'delete_everything')).length, 0);
    assert.equal((await inbox('nobody')).length, 0);
  });

  const built = resolve(here, '..', 'api', 'dist', 'notify', 'firestore.notifier.js');
  it('through the API\'s own notifier: written once, and relayed into the inbox', { skip: existsSync(built) ? false : 'run `npm run build` in api/ first' }, async () => {
    const { FirestoreNotifier, firestoreSink } = createRequire(import.meta.url)(built);
    const notifier = new FirestoreNotifier(firestoreSink('demo-unistay'));
    const notice = { uid: 'an-l', eventId: 'chain/plan-expiring 1', code: 'plan_expiring', args: { plan: 'Pro', days: '7' } };
    await notifier.tell(notice);
    await notifier.tell(notice);
    const found = await until(async () => (await withCode('an-l', 'plan_expiring'))[0], 'the plan notice');
    assert.match(found.body, /Pro ends in 7 day/);
    await until(() => gone('chain_plan-expiring_1'), 'the outbox document to be removed');
    assert.equal((await withCode('an-l', 'plan_expiring')).length, 1);
  });
});
