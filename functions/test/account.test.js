'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { chunk, bookingPatch, messagePatch, REVIEW_PATCH, reviewPatch } = require('../lib/account');

const UID = 'u1';

test('chunk splits into groups of at most 450, keeping order', () => {
  const items = Array.from({ length: 1000 }, (_, i) => i);
  const groups = chunk(items);
  assert.deepEqual(groups.map((g) => g.length), [450, 450, 100]);
  assert.deepEqual(groups.flat(), items);
  assert.deepEqual(chunk([]), []);
});

test('a student deleted: their details are cleared and an open request is cancelled by the system', () => {
  const booking = { studentId: UID, landlordId: 'l1', status: 'Pending', studentName: 'Sam', studentPhone: '01', notes: 'x' };
  assert.deepEqual(bookingPatch(booking, UID), {
    studentName: '', studentPhone: '', notes: '', status: 'Cancelled', updatedBy: 'system',
  });
});

test('an accepted request is cancelled too; a finished one keeps its status', () => {
  assert.deepEqual(bookingPatch({ studentId: 'x', landlordId: UID, status: 'Accepted' }, UID), {
    status: 'Cancelled', updatedBy: 'system',
  });
  assert.equal(bookingPatch({ studentId: 'x', landlordId: UID, status: 'Rejected' }, UID), null);
  assert.equal(bookingPatch({ studentId: 'x', landlordId: UID, status: 'Cancelled' }, UID), null);
});

test('a landlord deleted: their open requests are cancelled and the student details are kept', () => {
  const patch = bookingPatch({ studentId: 's1', landlordId: UID, status: 'Pending', studentName: 'Sam' }, UID);
  assert.deepEqual(patch, { status: 'Cancelled', updatedBy: 'system' });
});

test('a repeat over an already anonymised booking changes nothing', () => {
  const done = { studentId: UID, status: 'Cancelled', studentName: '', studentPhone: '', notes: '' };
  assert.equal(bookingPatch(done, UID), null);
});

test('messages keep their text; only the deleted person\'s name on their side is cleared', () => {
  assert.deepEqual(messagePatch({ senderId: UID, receiverId: 'x' }, UID), { senderName: '' });
  assert.deepEqual(messagePatch({ senderId: 'x', receiverId: UID }, UID), { receiverName: '' });
  assert.equal(messagePatch({ senderId: 'x', receiverId: 'y' }, UID), null);
});

test('a review keeps its rating and text; the author becomes a deleted user', () => {
  assert.deepEqual(REVIEW_PATCH, { userName: '', userAvatarUrl: null });
});

test('a message whose name is already blank gives no patch, so a retry writes nothing', () => {
  assert.equal(messagePatch({ senderId: UID, receiverId: 'x', senderName: '' }, UID), null);
  assert.equal(messagePatch({ senderId: 'x', receiverId: UID, receiverName: '' }, UID), null);
  assert.deepEqual(messagePatch({ senderId: UID, receiverId: 'x', senderName: 'Sam' }, UID), { senderName: '' });
});

test('a review whose author is already shown as deleted gives no patch', () => {
  assert.equal(reviewPatch({ userName: '', userAvatarUrl: null }), null);
  assert.deepEqual(reviewPatch({ userName: 'Sam', userAvatarUrl: 'https://x.test/a.png' }), REVIEW_PATCH);
  assert.deepEqual(reviewPatch({ userName: '', userAvatarUrl: 'https://x.test/a.png' }), REVIEW_PATCH);
});
