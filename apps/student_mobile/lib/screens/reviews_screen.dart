import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';


/// Review categories, in the order the form and the summary show them.
const _categoryKeys = ['Security', 'Cleanliness', 'Electricity', 'Water', 'Landlord', 'Value'];

class ReviewsScreen extends StatefulWidget {
  const ReviewsScreen({super.key, required this.propertyId});
  final String propertyId;

  @override
  State<ReviewsScreen> createState() => _ReviewsScreenState();
}

class _ReviewsScreenState extends State<ReviewsScreen> {
  /// How many reviews are asked for; "Load more" raises it.
  int _limit = PageSizes.reviews;
  late Stream<List<Review>> _reviews = _watch();
  late Stream<Property?> _listing = context.services.properties.watchById(widget.propertyId);

  Stream<List<Review>> _watch() => context.services.reviews.watchForProperty(widget.propertyId, limit: _limit);

  /// Reads both again after one of them could not be read.
  void _retry() => setState(() {
        _listing = context.services.properties.watchById(widget.propertyId);
        _reviews = _watch();
        _stars = null;
      });

  void _loadMore() => setState(() {
        _limit += PageSizes.reviews;
        _reviews = _watch();
      });

  /// The stars of every review, counted by the server once not all of them are loaded.
  Future<Map<int, int>>? _stars;
  int? _starsFor;

  /// Asked again when the listing's number of reviews, [count], changes.
  Future<Map<int, int>> _starCounts(int count) {
    if (_stars == null || _starsFor != count) {
      _starsFor = count;
      _stars = context.services.reviews.starCounts(propertyId);
    }
    return _stars!;
  }

  String get propertyId => widget.propertyId;

  // Asked once per signed-in student.
  String? _eligibilityFor;
  Future<bool>? _eligibility;

  /// Whether [userId] may review this listing. When that cannot be found out, writing stays open and
  /// the rules decide.
  Future<bool> _canReview(String userId) {
    if (_eligibilityFor != userId) {
      _eligibilityFor = userId;
      _eligibility = context.services.reviews.canReview(propertyId, userId).catchError((Object _) => true);
    }
    return _eligibility!;
  }

  String? _ownAskedFor;
  Future<Review?>? _own;

  /// The review of [userId], read by its id when it may be among those not loaded.
  Future<Review?> _ownReview(String userId) {
    if (_ownAskedFor != userId) {
      _ownAskedFor = userId;
      _own = context.services.reviews
          .find(Review.idFor(propertyId, userId))
          .then<Review?>((r) => r, onError: (Object _) => null);
    }
    return _own!;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final me = context.watch<SessionCubit>().state.profile;

    return StreamBuilder<Property?>(
      stream: _listing,
      builder: (context, listingSnap) {
        final prop = listingSnap.data;
        if (prop == null) {
          return Scaffold(
            backgroundColor: p.surface,
            appBar: SubHeader(title: context.l10n.commonReviews),
            body: listingSnap.connectionState == ConnectionState.waiting
                ? LoadingState(label: context.l10n.commonLoadingDots)
                : listingSnap.hasError
                ? PageState(
                    child: ErrorState(
                      title: context.l10n.listingLoadFailed,
                      retryLabel: context.l10n.commonRetry,
                      onRetry: _retry,
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.all(16),
                    child: EmptyState(icon: Icons.home_work_outlined, title: context.l10n.listingNoLongerAvailable),
                  ),
          );
        }
        return _reviewsPage(context, p, me, prop);
      },
    );
  }

  Widget _reviewsPage(BuildContext context, UniPalette p, UserProfile? me, Property prop) {
    return StreamBuilder<List<Review>>(
      stream: _reviews,
      builder: (context, snap) {
        final reviews = snap.data ?? const <Review>[];
        final loading = snap.connectionState == ConnectionState.waiting && !snap.hasData;
        final alreadyReviewed = me != null && reviews.any((r) => r.userId == me.id);
        // A full page, or a further one still on its way: there may be older ones.
        final partial = reviews.length >= _limit ||
            (snap.connectionState == ConnectionState.waiting && _limit > PageSizes.reviews);

        return Scaffold(
          backgroundColor: p.surface,
          appBar: SubHeader(title: context.l10n.commonReviews),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (partial)
                FutureBuilder<Map<int, int>>(
                  future: _starCounts(prop.reviewCount),
                  builder: (context, counted) => _Summary(prop: prop, stars: counted.data ?? const {}),
                )
              else
                _Summary(prop: prop, stars: _tally(reviews)),
              if (reviews.isNotEmpty) ...[
                const SizedBox(height: 20),
                _CategoryPills(reviews: reviews),
                if (partial) ...[
                  const SizedBox(height: 6),
                  Text(context.l10n.reviewsFromNewest(reviews.length),
                      style: TextStyle(fontSize: 12, color: p.textMuted)),
                ],
              ],
              const SizedBox(height: 20),
              if (snap.hasError)
                ErrorState(
                  title: context.l10n.reviewsLoadFailed,
                  retryLabel: context.l10n.commonRetry,
                  onRetry: _retry,
                )
              else if (loading)
                LoadingState(label: context.l10n.commonLoadingDots)
              else if (reviews.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Text(
                    context.l10n.reviewsEmpty,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: p.textSecondary),
                  ),
                )
              else ...[
                for (final r in reviews) ...[ReviewCard(review: r), const SizedBox(height: 16)],
                if (partial) LoadMoreButton(onPressed: _loadMore),
              ],
            ],
          ),
          bottomNavigationBar: Container(
            decoration: BoxDecoration(color: p.surface, border: Border(top: BorderSide(color: p.border))),
            padding: const EdgeInsets.all(16),
            child: SafeArea(
              top: false,
              child: partial && me != null && !alreadyReviewed
                  ? FutureBuilder<Review?>(
                      future: _ownReview(me.id),
                      builder: (context, own) => _writeBar(prop, me, own.data != null),
                    )
                  : _writeBar(prop, me, alreadyReviewed),
            ),
          ),
        );
      },
    );
  }

  /// The button that opens the review form, with the reason when only a visitor may use it.
  Widget _writeBar(Property prop, UserProfile? me, bool alreadyReviewed) {
    return FutureBuilder<bool>(
      future: me == null || alreadyReviewed ? null : _canReview(me.id),
      builder: (context, eligible) {
        final allowed = !alreadyReviewed && eligible.data == true;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!alreadyReviewed && eligible.data == false) ...[
              Text(
                context.l10n.reviewNeedsStay,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: context.palette.textSecondary),
              ),
              const SizedBox(height: 10),
            ],
            PrimaryButton(
              label: alreadyReviewed ? context.l10n.reviewAlreadyReviewed : context.l10n.reviewWrite,
              fontSize: 14,
              onPressed: allowed ? () => _writeReview(context, prop) : null,
            ),
          ],
        );
      },
    );
  }

  void _writeReview(BuildContext context, Property prop) {
    showModalCard<void>(
      context,
      title: context.l10n.reviewRateTitle(context.inSentence(prop.title)),
      builder: (_) => _ReviewForm(property: prop, screen: context),
    );
  }
}

/// The review form. What is filled in is kept on this device, for this account and listing, until
/// the review is published.
class _ReviewForm extends StatefulWidget {
  const _ReviewForm({required this.property, required this.screen});
  final Property property;

  /// The reviews screen's context, which shows the messages: the form is gone once published.
  final BuildContext screen;

  @override
  State<_ReviewForm> createState() => _ReviewFormState();
}

class _ReviewFormState extends State<_ReviewForm> {
  static const _defaultStars = 5;

  var _stars = _defaultStars;

  /// null means "same as the overall stars" until the student picks that category.
  final _categoryStars = List<int?>.filled(_categoryKeys.length, null);
  final _comment = TextEditingController();
  var _busy = false;

  late final LocalStore _store;
  late final String? _uid;
  late final String _draftKind = LocalStore.reviewDraft(widget.property.id);

  /// The comment as last kept or restored.
  var _keptComment = '';

  /// Set once the student changes something.
  bool _edited = false;
  bool _published = false;

  @override
  void initState() {
    super.initState();
    _store = widget.screen.services.local;
    _uid = widget.screen.read<SessionCubit>().state.profile?.id;
    _comment.addListener(() {
      // The controller also reports a moved cursor, which must not renew the draft.
      if (_comment.text == _keptComment) return;
      _keptComment = _comment.text;
      _keep();
    });
    unawaited(_restore());
  }

  Future<void> _restore() async {
    final uid = _uid;
    if (uid == null) return;
    final draft = await _store.read(uid, _draftKind);
    // What the student has changed meanwhile stands.
    if (draft == null || !mounted || _edited) return;
    int? star(Object? v) => v is int && v >= 1 && v <= 5 ? v : null;
    final categories = draft['categories'];
    final comment = draft['comment'];
    setState(() {
      _stars = star(draft['stars']) ?? _defaultStars;
      if (categories is List && categories.length == _categoryStars.length) {
        _categoryStars.setAll(0, categories.map(star));
      }
      if (comment is String) {
        _keptComment = comment;
        _comment.text = comment;
      }
    });
  }

  /// Keeps the form as it is now; a form with nothing filled in needs no draft.
  void _keep() {
    final uid = _uid;
    if (uid == null || _published) return;
    _edited = true;
    final blank =
        _comment.text.trim().isEmpty && _stars == _defaultStars && _categoryStars.every((s) => s == null);
    unawaited(blank
        ? _store.remove(uid, _draftKind)
        : _store.write(
            uid, _draftKind, {'stars': _stars, 'categories': [..._categoryStars], 'comment': _comment.text}));
  }

  int _effective(int i) => _categoryStars[i] ?? _stars;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _publish() async {
    if (_busy) return;
    final screen = widget.screen;
    final text = _comment.text;
    if (text.trim().isEmpty) {
      showToast(screen, screen.l10n.reviewCommentRequired, ToastType.error);
      return;
    }
    final me = screen.read<SessionCubit>().state.profile;
    if (me == null) return;
    final scores = [for (var i = 0; i < _categoryKeys.length; i++) _effective(i).toDouble()];
    setState(() => _busy = true);
    try {
      await screen.services.actions.addReview(
        me: me,
        property: widget.property,
        stars: _stars,
        comment: text,
        categories: ReviewCategories(
          security: scores[0],
          cleanliness: scores[1],
          electricity: scores[2],
          water: scores[3],
          landlord: scores[4],
          value: scores[5],
        ),
      );
      // Published, even when the form has been closed meanwhile.
      _published = true;
      unawaited(_store.remove(me.id, _draftKind));
      if (mounted) Navigator.of(context).pop();
      if (screen.mounted) showToast(screen, screen.l10n.reviewThanks);
    } on AppFailure catch (e) {
      if (mounted) setState(() => _busy = false);
      if (screen.mounted) showToast(screen, failureText(screen.l10n, e), ToastType.error);
    } catch (_) {
      if (mounted) setState(() => _busy = false);
      if (screen.mounted) showToast(screen, screen.l10n.reviewPublishFailed, ToastType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _StarPicker(
                value: _stars,
                size: 32,
                onChanged: (n) {
                  setState(() => _stars = n);
                  _keep();
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          // The stars go under the name where there is no room for them beside it.
          for (var i = 0; i < _categoryKeys.length; i++)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Text(reviewCategoryLabel(context.l10n, _categoryKeys[i]),
                    style: TextStyle(fontSize: 14, color: context.palette.textBody)),
                _StarPicker(
                  value: _effective(i),
                  size: 20,
                  onChanged: (n) {
                    setState(() => _categoryStars[i] = n);
                    _keep();
                  },
                ),
              ],
            ),
          const SizedBox(height: 12),
          UniTextField(
            controller: _comment,
            hint: context.l10n.reviewHint,
            maxLines: 3,
            minLines: 3,
            fontSize: 14,
            maxLength: Review.maxCommentLength,
          ),
          const SizedBox(height: 16),
          PrimaryButton(
            label: context.l10n.reviewPublish,
            height: 46,
            fontSize: 14,
            loading: _busy,
            onPressed: _publish,
          ),
        ],
      ),
    );
  }
}

/// Five tappable stars showing [value] (1..5).
class _StarPicker extends StatelessWidget {
  const _StarPicker({required this.value, required this.onChanged, this.size = 32});
  final int value;
  final ValueChanged<int> onChanged;
  final double size;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var n = 1; n <= 5; n++)
            IconButton(
              tooltip: context.l10n.reviewStars(n),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: () => onChanged(n),
              icon: Icon(
                n <= value ? Icons.star_rounded : Icons.star_outline_rounded,
                size: size,
                color: n <= value ? AppColors.amber400 : AppColors.slate300,
              ),
            ),
        ],
      );
}

/// How many of [reviews] give each number of stars.
Map<int, int> _tally(List<Review> reviews) =>
    {for (var n = 1; n <= 5; n++) n: reviews.where((r) => r.rating == n).length};

class _Summary extends StatelessWidget {
  const _Summary({required this.prop, required this.stars});
  final Property prop;

  /// How many reviews give each number of stars; empty while that is not known.
  final Map<int, int> stars;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // Share of reviews at each star level. With no reviews the bars stay empty.
    final total = stars.values.fold(0, (sum, n) => sum + n);
    double pct(int n) => total == 0 ? 0 : (stars[n] ?? 0) / total;

    // With large text the bars go under the score instead of beside it.
    final stacked = MediaQuery.textScalerOf(context).scale(10) > 13;
    final digit = MediaQuery.textScalerOf(context).scale(12);

    final score = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(prop.rating > 0 ? formatRating(prop.rating) : context.l10n.commonNew,
            style: TextStyle(fontSize: 36, fontWeight: FontWeight.w800, color: p.textPrimary, height: 1.1)),
        const SizedBox(height: 4),
        StarRow(rating: prop.rating),
        const SizedBox(height: 4),
        Text(context.l10n.reviewCountText(prop.reviewCount), style: TextStyle(fontSize: 12, color: p.textMuted)),
      ],
    );
    final bars = Column(
      children: [
        for (final n in [5, 4, 3, 2, 1])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                SizedBox(width: digit, child: Text('$n', style: TextStyle(fontSize: 12, color: p.textSecondary))),
                const SizedBox(width: 8),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: pct(n),
                      minHeight: 8,
                      backgroundColor: p.chip,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [score, const SizedBox(height: 12), bars],
      );
    }
    return Row(children: [score, const SizedBox(width: 24), Expanded(child: bars)]);
  }
}

/// Per-category averages over the real reviews. Only shown when there is at least one review.
class _CategoryPills extends StatelessWidget {
  const _CategoryPills({required this.reviews});
  final List<Review> reviews;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final values = <String, double>{
      for (final key in _categoryKeys)
        key: reviews.fold<double>(0, (s, r) => s + r.categories.asLabelledMap()[key]!) / reviews.length,
    };
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final e in values.entries)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(color: p.chip, borderRadius: BorderRadius.circular(999)),
            child: Text.rich(
              TextSpan(
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.textBody),
                children: [
                  TextSpan(text: reviewCategoryLabel(context.l10n, e.key)),
                  const TextSpan(text: ' '),
                  TextSpan(
                    text: formatRating(e.value),
                    style: TextStyle(fontWeight: FontWeight.w800, color: p.textPrimary),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
