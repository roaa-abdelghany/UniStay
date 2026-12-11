'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { precedes } = require('../lib/order');

const at = (seconds, nanoseconds = 0) => ({ seconds, nanoseconds });

test('the earlier createTime comes first, down to the nanosecond', () => {
  assert.equal(precedes({ id: 'b', createTime: at(5, 1) }, { id: 'a', createTime: at(5, 2) }), true);
  assert.equal(precedes({ id: 'a', createTime: at(6) }, { id: 'b', createTime: at(5, 999) }), false);
});

test('equal createTimes are ordered by id, so exactly one of two comes first', () => {
  const x = { id: 'x', createTime: at(7) };
  const y = { id: 'y', createTime: at(7) };
  assert.equal(precedes(x, y) !== precedes(y, x), true);
  assert.equal(precedes(x, x), false);
});

test('plain millisecond times are accepted', () => {
  assert.equal(precedes({ id: 'a', createTime: 1500 }, { id: 'b', createTime: 2000 }), true);
});
