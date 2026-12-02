'use strict';

// Undoes one review's effect on a listing's running average. `reviewCount` includes the review.
function withoutReview(rating, reviewCount, stars) {
  const n = Number(reviewCount) || 0;
  if (n <= 1) return { rating: 0, reviewCount: 0 };
  const total = (Number(rating) || 0) * n - stars;
  return { rating: total / (n - 1), reviewCount: n - 1 };
}

module.exports = { withoutReview };
