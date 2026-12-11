// Finders for the deck of recommendations, shared by the tests that look at it.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_mobile/widgets/recommendations.dart';

/// The card in front of the deck.
final frontCard = find.byWidgetPredicate((w) => w is RecommendationCard && w.front);

/// The cards drawn behind it, and any on their way out.
final backCards = find.byWidgetPredicate((w) => w is RecommendationCard && !w.front);

/// The deck's buttons.
final refuseButton = find.byKey(const ValueKey('deck-refuse'));
final undoButton = find.byKey(const ValueKey('deck-undo'));
final redoButton = find.byKey(const ValueKey('deck-redo'));

/// The titles in the deck's queue, the front card first.
List<String> deckTitles(WidgetTester tester) => [
      for (final section in tester.widgetList<RecommendationsSection>(find.byType(RecommendationsSection)))
        for (final pick in section.picks) pick.property.title,
    ];

String frontTitle(WidgetTester tester) => tester.widget<RecommendationCard>(frontCard).pick.property.title;
