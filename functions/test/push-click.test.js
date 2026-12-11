'use strict';
// What a push carries, and what the web apps' service workers do when it is tapped. The workers run
// here against stand-ins for the browser.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { noticeTarget } = require('../lib/messages');

test('a notice leads to its request, its screen or the inbox, by kind and id only', () => {
  assert.deepEqual(noticeTarget('booking_status', 'b1'), { kind: 'booking', id: 'b1' });
  assert.deepEqual(noticeTarget('new_visit_request', 'b2'), { kind: 'booking', id: 'b2' });
  assert.deepEqual(noticeTarget('verification_expired'), { kind: 'verification' });
  assert.deepEqual(noticeTarget('fridge_alarm'), { kind: 'room' });
  assert.deepEqual(noticeTarget('listing_published'), { kind: 'listings' });
  assert.deepEqual(noticeTarget('listing_limit'), { kind: 'listings' });
  for (const code of ['welcome', 'message_refused']) assert.deepEqual(noticeTarget(code), { kind: 'inbox' });
});

const APP = 'https://app.test/';

/** Loads a worker; `windows` are the app's open ones. */
function worker(app, windows = []) {
  const source = fs.readFileSync(path.join(__dirname, `../../apps/${app}/web/firebase-messaging-sw.js`), 'utf8');
  const listeners = {};
  const order = [];
  const opened = [];
  const shown = [];
  let background;
  const self = {
    location: { href: `${APP}firebase-messaging-sw.js` },
    addEventListener: (name, handler) => {
      order.push(name);
      listeners[name] = handler;
    },
    clients: {
      matchAll: async () => windows,
      openWindow: async (url) => opened.push(url),
    },
    registration: { showNotification: (title) => shown.push(title) },
  };
  vm.runInNewContext(source, {
    self,
    URL,
    URLSearchParams,
    importScripts: () => order.push('importScripts'),
    firebase: {
      initializeApp: () => {},
      messaging: () => ({ onBackgroundMessage: (handler) => (background = handler) }),
    },
  });
  /** Taps a notification carrying `data`; resolves once the worker is done. */
  const tap = async (data) => {
    const event = { stopped: false, closed: false, done: null };
    event.notification = { data, close: () => (event.closed = true) };
    event.stopImmediatePropagation = () => (event.stopped = true);
    event.waitUntil = (promise) => (event.done = promise);
    listeners.notificationclick(event);
    await event.done;
    return event;
  };
  return { tap, opened, order, shown, background: (payload) => background(payload) };
}

for (const app of ['student_mobile', 'landlord_mobile']) {
  test(`${app}: listens for taps before the Firebase scripts load`, () => {
    assert.deepEqual(worker(app).order.slice(0, 2), ['notificationclick', 'importScripts']);
  });

  test(`${app}: a tap opens the app at the route of the known ids`, async () => {
    const w = worker(app);
    // As the Firebase SDK shows a message, and as a worker's own notification would carry it.
    await w.tap({ FCM_MSG: { data: { kind: 'message', uid: 'u1', id: 'p__l__u1' } } });
    await w.tap({ kind: 'verification', uid: 'u1' });
    assert.deepEqual(w.opened, [
      `${APP}#/open?kind=message&uid=u1&id=p__l__u1`,
      `${APP}#/open?kind=verification&uid=u1`,
    ]);
  });

  test(`${app}: no address from the payload is ever opened`, async () => {
    const w = worker(app);
    for (const data of [
      undefined,
      {},
      { url: 'https://evil.test', uid: 'u1' },
      { FCM_MSG: { data: { kind: 'url', uid: 'u1', id: 'x' } } },
      { kind: 'booking', uid: 'u1', id: 'https://evil.test' },
      { kind: 'booking', uid: '../x', id: 'b' },
    ]) {
      const event = await w.tap(data);
      // Left to whoever else handles it.
      assert.equal(event.stopped, false);
    }
    // A link or address next to good ids is not used.
    await w.tap({ FCM_MSG: { fcmOptions: { link: 'https://evil.test' }, data: { kind: 'inbox', uid: 'u1', link: 'x' } } });
    assert.deepEqual(w.opened, [`${APP}#/open?kind=inbox&uid=u1`]);
  });

  test(`${app}: an open window is shown the route instead of opening another`, async () => {
    const posted = [];
    let focused = 0;
    const w = worker(app, [{ url: `${APP}#/home`, focus: async () => (focused += 1), postMessage: (m) => posted.push(m) }]);
    await w.tap({ kind: 'booking', uid: 'u1', id: 'b1' });
    assert.equal(focused, 1);
    assert.equal(w.opened.length, 0);
    assert.equal(posted.length, 1);
    assert.equal(posted[0].unistayOpen, '#/open?kind=booking&uid=u1&id=b1');
  });

  test(`${app}: a message with a notification is not shown twice`, () => {
    const w = worker(app);
    w.background({ notification: { title: 'T' } });
    assert.equal(w.shown.length, 0);
    w.background({ data: {} });
    assert.equal(w.shown.length, 1);
  });

  test(`${app}: the page takes the route from the worker`, () => {
    const page = fs.readFileSync(path.join(__dirname, `../../apps/${app}/web/index.html`), 'utf8');
    assert.match(page, /unistayOpen/);
    assert.match(page, /indexOf\('#\/open\?'\) === 0/);
  });
}
