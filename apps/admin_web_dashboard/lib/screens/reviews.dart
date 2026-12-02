import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../widgets/admin_ui.dart';

/// Latest reviews across all listings. Deleting a review recomputes the listing's rating.
class ReviewsScreen extends StatefulWidget {
  const ReviewsScreen({super.key, required this.services, required this.adminId});

  final UniStayServices services;
  final String adminId;

  @override
  State<ReviewsScreen> createState() => _ReviewsScreenState();
}

class _ReviewsScreenState extends State<ReviewsScreen> {
  static const _pageSize = 100;

  /// How many of the newest reviews are watched; "Load more" raises it.
  var _limit = _pageSize;
  late Stream<List<Review>> _reviews = widget.services.reviews.watchRecent(limit: _limit);
  final _busy = <String>{};
  String _query = '';

  /// Listing titles by id; each is looked up once. A missing entry shows the id.
  final _titles = <String, String>{};
  final _asked = <String>{};

  Future<void> _loadTitles(Iterable<String> ids) async {
    final wanted = ids.where(_asked.add).toList();
    if (wanted.isEmpty) return;
    var found = false;
    await Future.wait(wanted.map((id) async {
      try {
        final property = await widget.services.properties.getById(id);
        if (property != null) {
          _titles[id] = property.title;
          found = true;
        }
      } catch (_) {
        // The id is shown instead.
      }
    }));
    if (found && mounted) setState(() {});
  }

  void _loadMore() => setState(() {
        _limit += _pageSize;
        _reviews = widget.services.reviews.watchRecent(limit: _limit);
      });

  Future<void> _delete(Review review) async {
    final confirmed = await showConfirmDialog(
      context,
      title: context.l10n.adminDeleteReviewTitle,
      message: context.l10n.adminDeleteReviewMessage(
          context.inSentence(personNameText(context.l10n, review.userName))),
      confirmLabel: context.l10n.commonDelete,
      danger: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy.add(review.id));
    try {
      // False when the review was already removed or replaced: nothing was deleted, so say so.
      final deleted = await widget.services.reviews.delete(review);
      if (deleted) {
        await logAction(widget.services, widget.adminId, AdminAction.reviewDeleted, review.id,
            _titles[review.propertyId] ?? review.userName);
      }
      if (mounted) {
        showToast(context, deleted ? context.l10n.adminReviewDeleted : context.l10n.adminReviewAlreadyRemoved,
            deleted ? ToastType.success : ToastType.info);
      }
    } catch (_) {
      if (mounted) showToast(context, context.l10n.adminReviewDeleteFailed, ToastType.error);
    } finally {
      if (mounted) setState(() => _busy.remove(review.id));
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Review>>(
        stream: _reviews,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return PageState(
              child: ErrorState(
                title: context.l10n.adminReviewsLoadFailed,
                retryLabel: context.l10n.commonTryAgain,
                onRetry: () => setState(() {
                  _reviews = widget.services.reviews.watchRecent(limit: _limit);
                }),
              ),
            );
          }
          final reviews = snapshot.data;
          if (reviews == null) return LoadingState(label: context.l10n.commonLoadingDots);
          if (reviews.isEmpty) {
            return EmptyState(icon: Icons.rate_review_outlined, title: context.l10n.adminNoReviews);
          }
          final p = context.palette;
          // A full result means there may be older ones.
          final more = reviews.length >= _limit;
          _loadTitles(reviews.map((r) => r.propertyId));
          final shown = [
            for (final r in reviews)
              if (matchesQuery(_query, [r.userName, r.comment, _titles[r.propertyId] ?? ''])) r,
          ];
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: shown.length + 1 + (more ? 1 : 0),
            itemBuilder: (context, i) {
              if (i == 0) {
                return AdminBody(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      children: [
                        AdminSearchField(
                            hint: context.l10n.adminSearchReviews, onChanged: (v) => setState(() => _query = v)),
                        if (shown.isEmpty)
                          EmptyState(icon: Icons.search_off, title: context.l10n.adminNoReviewsMatch),
                      ],
                    ),
                  ),
                );
              }
              if (i == shown.length + 1) {
                return Padding(
                  padding: const EdgeInsets.all(12),
                  child: Center(
                    child: SmallButton(
                      label: context.l10n.commonLoadMore,
                      onPressed: _loadMore,
                      background: AppColors.primary,
                      foreground: Colors.white,
                    ),
                  ),
                );
              }
              final review = shown[i - 1];
              final title = _titles[review.propertyId];
              return AdminBody(
                child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${context.inSentence(personNameText(context.l10n, review.userName))} · '
                              '${formatRating(review.rating.toDouble())} / 5',
                              style: TextStyle(fontWeight: FontWeight.w700, color: p.textPrimary),
                            ),
                          ),
                          Text(
                            dateText(context.l10n, review.createdAt),
                            style: TextStyle(fontSize: 14, color: p.textSecondary),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      UserText(review.comment, style: TextStyle(color: p.textBody)),
                      const SizedBox(height: 4),
                      UserText(
                        title ?? context.l10n.adminListingId(review.propertyId),
                        style: TextStyle(fontSize: 14, color: p.textSecondary),
                      ),
                      const SizedBox(height: 12),
                      SmallButton(
                        label: context.l10n.commonDelete,
                        onPressed: _busy.contains(review.id) ? null : () => _delete(review),
                        background: AppColors.rose600,
                        foreground: Colors.white,
                      ),
                    ],
                  ),
                ),
                ),
              );
            },
          );
        },
      );
}
