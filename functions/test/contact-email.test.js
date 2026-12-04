'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { landlordEmail } = require('../lib/contact-email');

function setUp({ docs = {}, user = { email: 'owner@example.test', emailVerified: true } } = {}) {
  const all = { 'properties/p1': { landlordId: 'l1' }, ...docs };
  const db = { doc: (path) => ({ get: async () => ({ exists: path in all, data: () => all[path] }) }) };
  const read = [];
  const auth = {
    getUser: async (id) => {
      read.push(id);
      if (user instanceof Error) throw user;
      return user;
    },
  };
  const call = (uid = 's1', data = { propertyId: 'p1' }) => landlordEmail({ db, auth }, { uid, data });
  return { call, read };
}

const refused = (code) => (error) => error.code === code;
const stay = { 'stays/p1__s1': { studentId: 's1' } };

test('a student with a stay is given the address', async () => {
  const { call, read } = setUp({ docs: stay });
  assert.deepEqual(await call(), { email: 'owner@example.test' });
  assert.deepEqual(read, ['l1']);
});

test('without a stay, or with one of another student, it is refused and not read', async () => {
  const { call, read } = setUp({ docs: stay });
  await assert.rejects(call('s2'), refused('permission-denied'));
  const none = setUp();
  await assert.rejects(none.call(), refused('permission-denied'));
  await assert.rejects(none.call('s1', { propertyId: 'gone' }), refused('permission-denied'));
  assert.deepEqual([...read, ...none.read], []);
});

test('a blocked student is refused', async () => {
  const { call } = setUp({ docs: { ...stay, 'users/l1/blocked/s1': {} } });
  await assert.rejects(call(), refused('permission-denied'));
});

test("the listing's owner is given their own", async () => {
  assert.deepEqual(await setUp().call('l1'), { email: 'owner@example.test' });
});

test('an unconfirmed, disabled or missing address is given as none', async () => {
  const gone = Object.assign(new Error('gone'), { code: 'auth/user-not-found' });
  for (const user of [
    { email: 'a@example.test', emailVerified: false },
    { email: 'a@example.test', emailVerified: true, disabled: true },
    { emailVerified: true },
    gone,
  ]) {
    assert.deepEqual(await setUp({ docs: stay, user }).call(), { email: '' });
  }
});

test('another failure is not taken for no address', async () => {
  await assert.rejects(setUp({ docs: stay, user: new Error('unavailable') }).call(), /unavailable/);
});

test('who is not signed in or names no listing is refused', async () => {
  const { call } = setUp({ docs: stay });
  await assert.rejects(call(null), refused('unauthenticated'));
  for (const propertyId of [undefined, '', 'a/b', '..', 'x'.repeat(129)]) {
    await assert.rejects(call('s1', { propertyId }), refused('invalid-argument'));
  }
});
