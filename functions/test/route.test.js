'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { MAX_WAIT_MS, SPACING_MS, createTurns, walkingRoute } = require('../lib/route');

const AIN_SHAMS = 'Ain Shams University';
const KEPT = `routeCache/p1/campuses/${AIN_SHAMS}`;

function fakeDb(docs) {
  return {
    docs,
    doc: (path) => ({
      get: async () => ({ exists: path in docs, data: () => docs[path] }),
      set: async (value) => {
        docs[path] = value;
      },
    }),
  };
}

const answer = (body, status = 200) => ({ status, json: async () => body });
const found = answer({ code: 'Ok', routes: [{ geometry: 'abc', distance: 1329.8, duration: 1063.8 }] });

function setUp({ reply = found, listing = { lat: 30.0715, lng: 31.279 }, env = {} } = {}) {
  const db = fakeDb(listing ? { 'properties/p1': listing } : {});
  const asked = [];
  const deps = {
    db,
    env,
    turn: async () => true,
    now: () => 5,
    fetcher: async (url, options) => {
      asked.push({ url, options });
      if (reply instanceof Error) throw reply;
      return reply;
    },
  };
  const call = (data = { propertyId: 'p1', university: AIN_SHAMS }, uid = 'u1') =>
    walkingRoute(deps, { uid, data });
  return { db, asked, call, deps };
}

const refused = (code) => (error) => error.code === code;

test('a route is asked for once, then answered from what was kept', async () => {
  const { asked, call, db } = setUp();
  assert.deepEqual(await call(), { points: 'abc', meters: 1330 });
  assert.deepEqual(await call(), { points: 'abc', meters: 1330 });
  assert.equal(asked.length, 1);
  assert.equal(db.docs[KEPT].meters, 1330);
});

test('only the two positions are sent, on foot, from the campus to the listing', async () => {
  const { asked, call } = setUp();
  await call();
  assert.equal(
    asked[0].url,
    'https://routing.openstreetmap.de/routed-foot/route/v1/foot/31.285000,30.077000;31.279000,30.071500' +
      '?overview=full&geometries=polyline&steps=false&alternatives=false',
  );
  assert.deepEqual(Object.keys(asked[0].options.headers), ['User-Agent']);
  assert.ok(!JSON.stringify(asked[0]).includes('u1'));
});

test('a moved pin is asked for again', async () => {
  const { asked, call, db } = setUp();
  await call();
  db.docs['properties/p1'] = { lat: 30.07, lng: 31.28 };
  await call();
  assert.equal(asked.length, 2);
});

test('no way on foot is kept as such', async () => {
  const { asked, call } = setUp({ reply: answer({ code: 'NoRoute' }, 400) });
  assert.deepEqual(await call(), { points: null, meters: null });
  await call();
  assert.equal(asked.length, 1);
});

test('a failed or unreadable answer is not kept', async () => {
  for (const reply of [new Error('offline'), answer(null, 502), answer({ code: 'TooBig' }, 400)]) {
    const { asked, call, db } = setUp({ reply });
    await assert.rejects(call(), refused('unavailable'));
    await assert.rejects(call(), refused('unavailable'));
    assert.equal(asked.length, 2);
    assert.ok(!(KEPT in db.docs));
  }
});

test('who is not signed in, an unknown campus, a strange id or a missing listing are refused', async () => {
  const { asked, call } = setUp();
  await assert.rejects(call(undefined, null), refused('unauthenticated'));
  for (const data of [
    {},
    { propertyId: 'p1', university: 'toString' },
    { propertyId: 'a/b', university: AIN_SHAMS },
    { propertyId: '..', university: AIN_SHAMS },
    { propertyId: 'x'.repeat(129), university: AIN_SHAMS },
  ]) {
    await assert.rejects(call(data), refused('invalid-argument'));
  }
  await assert.rejects(call({ propertyId: 'gone', university: AIN_SHAMS }), refused('not-found'));
  assert.equal(asked.length, 0);
});

test('a listing without a pin, or too far to walk, is not asked for', async () => {
  for (const listing of [{}, { lat: 31.2, lng: 29.9 }]) {
    const { asked, call } = setUp({ listing });
    assert.deepEqual(await call(), { points: null, meters: null });
    assert.equal(asked.length, 0);
  }
});

test('the service can be switched off or replaced', async () => {
  const off = setUp({ env: { ROUTING_URL: 'off' } });
  await assert.rejects(off.call(), refused('unavailable'));
  assert.equal(off.asked.length, 0);

  const other = setUp({ env: { ROUTING_URL: 'https://routes.example.test/' } });
  await other.call();
  assert.ok(other.asked[0].url.startsWith('https://routes.example.test/route/v1/foot/'));
});

test('without a turn the service is not asked', async () => {
  const { asked, call, deps } = setUp();
  deps.turn = async () => false;
  await assert.rejects(call(), refused('unavailable'));
  assert.equal(asked.length, 0);
});

test('turns are a second apart, and a long queue is turned away', async () => {
  let at = 1000;
  const waits = [];
  const turn = createTurns({ now: () => at, wait: async (ms) => waits.push(ms) });
  const outcomes = [];
  for (let i = 0; i < 8; i++) outcomes.push(await turn());
  const served = outcomes.filter(Boolean).length;
  assert.equal(served, Math.floor(MAX_WAIT_MS / SPACING_MS) + 1);
  assert.deepEqual(waits, Array.from({ length: served - 1 }, (_, i) => (i + 1) * SPACING_MS));
  at += served * SPACING_MS;
  assert.equal(await turn(), true);
});
