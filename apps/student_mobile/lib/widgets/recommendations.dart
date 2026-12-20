import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../state/learning_cubit.dart';
import '../state/student_state.dart';
import 'motion.dart';
import 'property_cards.dart';
import 'recommendation_deck.dart';

/// A recommendation with the listing it points at.
typedef RecommendedListing = ({AIRecommendation rec, Property property});

/// The recommendations on the home screen: a deck with the best match in front and the next ones
/// behind it. Every height follows its content, so large text is never clipped.
class RecommendationsSection extends StatelessWidget {
  const RecommendationsSection({
    super.key,
    required this.picks,
    this.onSaveTap,
    this.onOpen,
    this.campus,
    this.onRefuse,
    this.onUndo,
    this.onRedo,
    this.move,
    this.refused = 0,
    this.passed = 0,
    this.hidden = 0,
    this.onShowHidden,
  });

  /// New listings keep a place among every this many cards of the queue.
  static const page = 3;

  /// The deck's queue, the front card first.
  final List<RecommendedListing> picks;

  /// Called with a listing's id when its heart is tapped, before it is saved or unsaved.
  final ValueChanged<String>? onSaveTap;

  /// Called with a listing's id when its card is tapped, before its page opens.
  final ValueChanged<String>? onOpen;

  /// The campus distances are shown from.
  final String? campus;

  /// Refuses the front card, which leaves to a side of the screen (-1 left, 1 right); false when it
  /// was not taken. Without it the deck offers no refusing.
  final bool Function(Property property, int side)? onRefuse;

  /// Null when there is nothing to undo or to redo.
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;

  /// The last refusal, undo or redo, for the deck to show.
  final DeckMove? move;

  /// How many cards were refused on this deck: the position counter starts after them.
  final int refused;

  /// How many listings that would be in this deck are left out because of "Not interested".
  final int passed;

  /// How many listings are left out because of "Not interested" altogether, and what brings them
  /// back.
  final int hidden;
  final VoidCallback? onShowHidden;

  @override
  Widget build(BuildContext context) {
    if (picks.isEmpty && passed == 0) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(hidden: hidden, onShowHidden: onShowHidden),
        const SizedBox(height: 4),
        RecommendationDeck(
          picks: picks,
          campus: campus,
          onSaveTap: onSaveTap,
          onOpen: onOpen,
          onRefuse: onRefuse,
          onUndo: onUndo,
          onRedo: onRedo,
          move: move,
          refused: refused,
          passed: passed,
          onShowHidden: onShowHidden,
        ),
      ],
    );
  }
}

/// How many listings "Not interested" leaves out, and the button that brings them back.
class _HiddenNote extends StatelessWidget {
  const _HiddenNote({required this.hidden, required this.onShow});

  final int hidden;
  final VoidCallback? onShow;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.l10n.recHiddenCount(hidden), style: TextStyle(fontSize: 14, color: p.textBody)),
        TextButton.icon(
          onPressed: onShow,
          style: TextButton.styleFrom(foregroundColor: p.primaryText),
          icon: const Icon(Icons.restore_rounded, size: 18),
          label: Text(context.l10n.recShowAgain, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.hidden, required this.onShowHidden});

  final int hidden;
  final VoidCallback? onShowHidden;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.navy, AppColors.primary, AppColors.brightBlue],
            ),
          ),
          child: const Icon(Icons.lightbulb_outline_rounded, size: 16, color: AppColors.amber300),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.l10n.homeAiRecommended,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.textPrimary)),
              Text(context.l10n.homeAiSubtitle, style: TextStyle(fontSize: 12, color: p.textSecondary)),
              // On a line of its own, so that neither it nor the title is squeezed by large text.
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  onPressed: () => showWhyRecommended(context, hidden: hidden, onShowHidden: onShowHidden),
                  style: TextButton.styleFrom(
                    foregroundColor: p.primaryText,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: const Icon(Icons.help_outline_rounded, size: 16),
                  label: Text(context.l10n.recWhy,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The sheet that says what the recommendations are worked out from, holds the learning settings and
/// brings back the [hidden] listings marked "Not interested".
Future<void> showWhyRecommended(BuildContext context, {int hidden = 0, VoidCallback? onShowHidden}) =>
    showModalCard<void>(
      context,
      title: context.l10n.recWhy,
      builder: (sheet) {
        final p = sheet.palette;
        final l = sheet.l10n;
        final body = TextStyle(fontSize: 14, color: p.textBody);
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l.recWhyIntro, style: body),
              const SizedBox(height: 8),
              for (final (icon, text) in [
                (Icons.visibility_outlined, l.recWhyViews),
                (Icons.favorite_border_rounded, l.recWhySaves),
                (Icons.calendar_today_outlined, l.recWhyRequests),
                (Icons.search_rounded, l.recWhySearches),
                (Icons.account_balance_wallet_outlined, l.recWhyBudget),
                (Icons.school_outlined, l.recWhyCampus),
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, size: 18, color: p.primaryText),
                      const SizedBox(width: 10),
                      Expanded(child: Text(text, style: body)),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              Text(l.recWhyNote, style: TextStyle(fontSize: 14, color: p.textSecondary)),
              const _LearningSettings(),
              if (hidden > 0 && onShowHidden != null) ...[
                const SizedBox(height: 12),
                _HiddenNote(
                  hidden: hidden,
                  onShow: () {
                    Navigator.of(sheet).pop();
                    onShowHidden();
                  },
                ),
              ],
            ],
          ),
        );
      },
    );

/// The learning switch and the button that forgets what was learned. Nothing where the app does not
/// learn.
class _LearningSettings extends StatelessWidget {
  const _LearningSettings();

  @override
  Widget build(BuildContext context) {
    final learning = context.watch<LearningCubit?>();
    if (learning == null) return const SizedBox.shrink();
    final p = context.palette;
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(height: 24, color: p.border),
        // The sheet's own colour lies between this and the sheet's Material, which would hide it.
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: learning.state.enabled,
            onChanged: learning.setEnabled,
            title: Text(l.recLearnTitle,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
          ),
        ),
        Text(l.recLearnBody, style: TextStyle(fontSize: 14, color: p.textBody)),
        const SizedBox(height: 6),
        Text(l.recLearnDevice, style: TextStyle(fontSize: 14, color: p.textSecondary)),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            // Nothing to forget until something has been learned.
            onPressed: learning.state.weights.isEmpty ? null : learning.reset,
            style: TextButton.styleFrom(foregroundColor: p.primaryText),
            icon: const Icon(Icons.restart_alt_rounded, size: 18),
            label: Text(l.recLearnReset, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          ),
        ),
      ],
    );
  }
}

/// One recommended listing, as a card of the deck: photo, save button, match and up to three
/// reasons, title, price, distance, rating and the trust badges.
class RecommendationCard extends StatelessWidget {
  const RecommendationCard({
    super.key,
    required this.pick,
    required this.photoHeight,
    this.campus,
    this.onSaveTap,
    this.onOpen,
    this.semanticActions,
    this.overlay,
    this.front = true,
  });

  static const radius = 20.0;

  /// Whether it is the card in front, the one that can be seen whole and touched.
  final bool front;

  final RecommendedListing pick;
  final double photoHeight;
  final String? campus;
  final ValueChanged<String>? onSaveTap;
  final ValueChanged<String>? onOpen;

  /// What screen readers can do with the card besides opening it.
  final Map<CustomSemanticsAction, VoidCallback>? semanticActions;

  /// Drawn over the whole card, taking no touches.
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (:rec, :property) = pick;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: photoHeight,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ListingHero(
                tag: listingPhotoTag(PhotoPlace.recommended, property.id),
                child: NetImage(url: property.coverPhoto),
              ),
              PositionedDirectional(
                top: 12,
                start: 12,
                // Leaves room for the heart.
                end: 62,
                child: Align(
                  alignment: AlignmentDirectional.topStart,
                  child: Pill(
                    label: context.l10n.homeMatchScore(rec.matchScore),
                    icon: Icons.lightbulb_outline_rounded,
                    background: AppColors.primary,
                    foreground: Colors.white,
                    fontSize: 12,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  ),
                ),
              ),
              PositionedDirectional(
                top: 6,
                end: 6,
                // Behind the front card a heart would only peek out as a smudge: it comes in as the
                // card reaches the front.
                child: AnimatedOpacity(
                  opacity: front ? 1 : 0,
                  duration: motionDuration(context, const Duration(milliseconds: 200)),
                  // A drag that starts on the heart is not a swipe of the card: this takes it first.
                  child: RawGestureDetector(
                    excludeFromSemantics: true,
                    gestures: {
                      DeckDragRecognizer: GestureRecognizerFactoryWithHandlers<DeckDragRecognizer>(
                        () => DeckDragRecognizer(),
                        (recognizer) => recognizer
                          ..gestureSettings = MediaQuery.maybeGestureSettingsOf(context)
                          ..onStart = (_) {},
                      ),
                    },
                    child: HeartOverlayButton(
                      propertyId: property.id,
                      size: 40,
                      onToggle: onSaveTap == null ? null : () => onSaveTap!(property.id),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              UserText(property.title,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: p.textPrimary)),
              const SizedBox(height: 6),
              PriceText(
                rent: property.monthlyRent,
                suffix: context.l10n.commonPerMonth,
                fontSize: 20,
                suffixSize: 14,
                color: p.primaryText,
                wrap: true,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _Distance(property: property, campus: campus),
                  RatingLabel(rating: property.rating, newLabel: context.l10n.commonNew),
                ],
              ),
              if (trustBadges(context, property) case final badges?)
                Padding(padding: const EdgeInsets.only(top: 10), child: badges),
              if (rec.reasons.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final reason in rec.reasons.take(3))
                      Pill(
                        label: recommendationReasonLabel(context.l10n, reason),
                        background: p.primarySoft,
                        foreground: p.primaryText,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(color: context.isDark ? AppColors.slate700 : AppColors.slate200),
    );
    return Semantics(
      container: true,
      customSemanticsActions: semanticActions,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: context.isDark ? 0.45 : 0.10),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Material(
          color: p.surface,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: Stack(
            // As tall as the content, or as tall as the front card when it lies behind that.
            fit: StackFit.passthrough,
            children: [
              InkWell(
                // The deck takes the keyboard focus, which stays while its cards change.
                canRequestFocus: false,
                onTap: () {
                  onOpen?.call(property.id);
                  openRecommendation(context, property);
                },
                child: OverflowBox(
                  alignment: Alignment.topCenter,
                  minHeight: 0,
                  maxHeight: double.infinity,
                  fit: OverflowBoxFit.deferToChild,
                  child: content,
                ),
              ),
              if (overlay case final over?) Positioned.fill(child: IgnorePointer(child: over)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens the page of a recommended listing, its photo moving there from the card.
void openRecommendation(BuildContext context, Property property) => openProperty(context, property.id,
    from: ListingOpening(preview: property, photoTag: listingPhotoTag(PhotoPlace.recommended, property.id)));

class _Distance extends StatelessWidget {
  const _Distance({required this.property, required this.campus});
  final Property property;
  final String? campus;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.location_on_outlined, size: 15, color: p.primaryText),
        const SizedBox(width: 3),
        Flexible(
          child: Text(listingDistanceText(context.l10n, property, campus: campus),
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.textSecondary)),
        ),
      ],
    );
  }
}
