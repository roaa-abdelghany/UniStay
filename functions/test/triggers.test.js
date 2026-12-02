'use strict';
// The order of steps within a trigger (index.js), with the steps themselves replaced.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const capacity = require('../lib/capacity');
const replyTimes = require('../lib/reply-times');

// A demo project, and nothing listening: no step here reaches a database.
process.env.GCLOUD_PROJECT = 'demo-unistay';
process.env.FIREBASE_CONFIG = JSON.stringify({ projectId: 'demo-unistay', storageBucket: 'demo-unistay.appspot.com' });
process.env.FIRESTORE_EMULATOR_HOST = '127.0.0.1:1';

const steps = [];
// Replaced before index.js takes them.
capacity.decideAcceptance = async () => {
  steps.push('capacity');
  return { result: 'skipped' };
};
capacity.releaseBed = async () => steps.push('bed');
replyTimes.recordBookingAnswer = async () => {
  steps.push('reply time');
  throw new Error('unavailable');
};
const profileSteps = [];
const stub = (module, name) => {
  module[name] = async () => {
    profileSteps.push(name);
    return { pending: false };
  };
};
stub(require('../lib/contacts'), 'followRename');
stub(require('../lib/conversations'), 'followNameInConversations');
stub(require('../lib/student-cards'), 'syncStudentCard');
stub(require('../lib/identity'), 'syncIdentity');
const daily = require('../lib/daily');
const counted = [];
daily.countView = async (db, view) => counted.push(view.eventId);
const triggers = require('../index');
const { onBookingUpdated } = triggers;

/** The event of a booking changing from `before` to `after`. */
const change = (before, after) => ({
  id: 'e1',
  time: new Date().toISOString(),
  params: { id: 'b1' },
  data: {
    before: { data: () => before },
    after: { data: () => after, ref: {}, createTime: { toMillis: () => 0 } },
  },
});

const booking = { studentId: 's', landlordId: 'l', propertyId: 'p', status: 'Pending', updatedBy: 's' };

test('capacity is enforced before the reply time is counted, whose failure cannot hold it back', async () => {
  const accepted = { ...booking, status: 'Accepted', updatedBy: 'l' };
  await assert.rejects(onBookingUpdated.run(change(booking, accepted)), /unavailable/);
  assert.deepEqual(steps, ['capacity', 'reply time']);

  steps.length = 0;
  const rejected = { ...booking, status: 'Rejected', updatedBy: 'l', bedTaken: true };
  await assert.rejects(onBookingUpdated.run(change(booking, rejected)), /unavailable/);
  assert.deepEqual(steps, ['bed', 'reply time']);
});

/** The event of a profile written from `before` to `after` (null for none). */
const written = (before, after) => {
  const snap = (data) => ({ exists: data !== null, get: (key) => data?.[key] });
  return { id: 'p1', time: new Date().toISOString(), params: { uid: 'u' }, data: { before: snap(before), after: snap(after) } };
};

test('one trigger follows a profile, and does only what the change needs', async () => {
  assert.deepEqual(
    ['onProfileRenamed', 'onStudentProfileWritten', 'onProfilePhoneWritten'].filter((name) => triggers[name]),
    [],
  );
  const profile = { name: 'Sam', role: 'student', university: 'U', phone: '010 0000 0000', favorites: [] };
  const run = async (before, after) => {
    profileSteps.length = 0;
    await triggers.onProfileWritten.run(written(before, after));
    return [...profileSteps].sort();
  };
  assert.deepEqual(await run(profile, { ...profile, favorites: ['p'], recentlyViewed: ['p'] }), []);
  assert.deepEqual(await run(profile, { ...profile, name: 'Samira' }),
    ['followNameInConversations', 'followRename', 'syncStudentCard']);
  assert.deepEqual(await run(profile, { ...profile, phone: '011 1111 1111' }), ['syncIdentity']);
  assert.deepEqual(await run(profile, { ...profile, university: 'V' }), ['syncStudentCard']);
});

test('a figure is not counted for an event a day old', async () => {
  const at = (id, ageMs) => ({ id, time: new Date(Date.now() - ageMs).toISOString(), params: { id: 'p', uid: 'u' } });
  await triggers.onListingViewed.run(at('fresh', 23 * 60 * 60 * 1000));
  await triggers.onListingViewed.run(at('stale', 25 * 60 * 60 * 1000));
  assert.deepEqual(counted, ['fresh']);
});

test('instances are capped, the chat bot hardest', () => {
  assert.equal(triggers.assistantChat.__endpoint.maxInstances, 2);
  assert.equal(triggers.onMessageWritten.__endpoint.maxInstances, 5);
});
