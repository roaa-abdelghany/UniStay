import 'package:unistay_domain/unistay_domain.dart';

import 'api_client.dart';
import 'api_poll.dart';

/// Reviews served by the UniStay API (`/v1/listings/:id/reviews`), for builds with the `reviews` area on.
/// The admin's "latest reviews across all listings" is not in the API yet: [fallback] (Firestore) answers it.
class ApiReviewRepository implements ReviewRepository {
  ApiReviewRepository(this._api, this.fallback, {this.pollEvery = const Duration(seconds: 30)});

  final ApiClient _api;
  final ReviewRepository fallback;
  final Duration pollEvery;

  String _path(String propertyId) => '/v1/listings/${Uri.encodeComponent(propertyId)}';

  Review _parse(Object? json) {
    final m = Map<String, dynamic>.from(json as Map);
    return Review.fromMap('${m['id']}', m);
  }

  Future<List<Review>> _of(String propertyId) async {
    try {
      final list = ((await _api.get('${_path(propertyId)}/reviews')) as List).map(_parse).toList();
      return list..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  @override
  Stream<List<Review>> watchForProperty(String propertyId, {required int limit}) =>
      pollStream(() async => (await _of(propertyId)).take(limit).toList(), pollEvery);

  @override
  Future<Map<int, int>> starCounts(String propertyId) async {
    final counts = {for (var s = 1; s <= 5; s++) s: 0};
    for (final r in await _of(propertyId)) {
      if (counts.containsKey(r.rating)) counts[r.rating] = counts[r.rating]! + 1;
    }
    return counts;
  }

  @override
  Future<List<Review>> allForProperties(List<String> propertyIds) async =>
      [for (final list in await Future.wait(propertyIds.map(_of))) ...list];

  @override
  Stream<List<Review>> watchRecent({int limit = 100}) => fallback.watchRecent(limit: limit);

  @override
  Future<Review?> find(String reviewId) async {
    final at = reviewId.indexOf('__');
    if (at < 0) return null;
    final propertyId = reviewId.substring(0, at);
    for (final r in await _of(propertyId)) {
      if (r.id == reviewId) return r;
    }
    return null;
  }

  @override
  Future<bool> canReview(String propertyId, String userId) async {
    // The API answers for the person who is signed in; [userId] is always that person.
    try {
      final r = await _api.get('${_path(propertyId)}/can-review') as Map;
      return r['canReview'] == true;
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  @override
  Future<void> add(Review review) async {
    try {
      await _api.post('${_path(review.propertyId)}/reviews', {
        'rating': review.rating,
        'categories': review.categories.toMap(),
        'comment': review.comment,
      });
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  @override
  Future<bool> delete(Review review) async {
    try {
      await _api.delete('${_path(review.propertyId)}/reviews/${Uri.encodeComponent(review.userId)}');
      return true;
    } on ApiException catch (e) {
      if (e.notFound) return false;
      throw e.toFailure();
    }
  }
}
