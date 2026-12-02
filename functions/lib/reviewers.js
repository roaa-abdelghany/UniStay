'use strict';

const { createHash } = require('node:crypto');

// Id of properties/{pid}/reviewers/{key}, which allows one review per email address: the SHA-256
// of the address in lower case. firestore.rules and the app compute the same value.
function reviewerKey(email) {
  return createHash('sha256').update(String(email).toLowerCase(), 'utf8').digest('hex');
}

module.exports = { reviewerKey };
