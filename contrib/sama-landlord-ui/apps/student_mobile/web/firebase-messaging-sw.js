// Background push handler for the web app. Config mirrors lib/firebase_options.dart (web).
// A tapped notification opens the app on what it is about. Registered before the Firebase scripts,
// whose own click handler would otherwise answer first. The address is built here from the known
// ids of the payload, never taken from it. (The same code is in both apps' workers, and
// functions/test/push-click.test.js checks them.)
self.addEventListener('notificationclick', (event) => {
  const hash = openHash(event.notification.data);
  if (!hash) return;
  event.stopImmediatePropagation();
  event.notification.close();
  event.waitUntil(openApp(hash));
});

/** The app's `#/open?...` route for a notification's data; '' when it names nothing. */
function openHash(data) {
  const sent = (data && data.FCM_MSG && data.FCM_MSG.data) || data || {};
  const id = /^[A-Za-z0-9_-]{1,400}$/;
  if (!['message', 'booking', 'verification', 'listings', 'inbox'].includes(sent.kind)) return '';
  if (!id.test(sent.uid || '') || (sent.id && !id.test(sent.id))) return '';
  const query = new URLSearchParams({ kind: sent.kind, uid: sent.uid });
  if (sent.id) query.set('id', sent.id);
  return `#/open?${query}`;
}

/** Shows `hash` in an open window of the app (see index.html), or in a new one. */
async function openApp(hash) {
  const app = new URL('./', self.location.href).href;
  const windows = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
  const open = windows.find((w) => w.url.startsWith(app));
  if (!open) {
    await self.clients.openWindow(app + hash);
    return;
  }
  await open.focus();
  open.postMessage({ unistayOpen: hash });
}

importScripts('https://www.gstatic.com/firebasejs/10.14.1/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.14.1/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyBwTQPh6D6E3RnLQ6Uuk1iURgtjwzod5rQ',
  appId: '1:906623287333:web:808f928c0c9dccbeebffcc',
  messagingSenderId: '906623287333',
  projectId: 'unistay-196e7',
  authDomain: 'unistay-196e7.firebaseapp.com',
  storageBucket: 'unistay-196e7.firebasestorage.app',
});

const messaging = firebase.messaging();

messaging.onBackgroundMessage((payload) => {
  // The SDK has already shown a message that has a notification of its own.
  if (payload.notification) return;
  self.registration.showNotification('UniStay', { icon: 'icons/Icon-192.png' });
});
