import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_mobile/screens/assistant_screen.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import 'fakes.dart';

class _FakeAssistant implements AssistantRepository {
  final asked = <(String, String)>[];
  Completer<AssistantReply> next = Completer<AssistantReply>();

  @override
  Future<AssistantReply> ask(String message, {required String language}) {
    asked.add((message, language));
    return next.future;
  }
}

Future<void> _pump(WidgetTester tester, AssistantRepository assistant) async {
  SharedPreferences.setMockInitialValues({});
  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        RepositoryProvider<UniStayServices>.value(value: buildServices(assistant: assistant)),
        BlocProvider<SettingsCubit>(create: (_) => SettingsCubit()),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const AssistantScreen(),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('a suggestion is sent and the answer shows its listings', (tester) async {
    final assistant = _FakeAssistant();
    await _pump(tester, assistant);

    await tester.tap(find.text('Rooms under 3000 near Cairo University'));
    await tester.pump();
    expect(assistant.asked, [('Rooms under 3000 near Cairo University', 'en')]);
    expect(find.bySemanticsLabel('The assistant is answering'), findsOneWidget);

    assistant.next.complete(const AssistantReply(
      text: 'I found 1 place.',
      listings: [
        AssistantListing(
            id: 'a', title: 'Nile View Flat', area: 'Dokki', university: 'Cairo University, Giza', monthlyRent: 3000),
      ],
      suggestions: ['Show cheaper ones'],
    ));
    await tester.pumpAndSettle();

    expect(find.text('I found 1 place.'), findsOneWidget);
    expect(find.text('Nile View Flat'), findsOneWidget);
    expect(find.text('Show cheaper ones'), findsOneWidget);
    expect(find.bySemanticsLabel('The assistant is answering'), findsNothing);
  });

  testWidgets('the card of an inspected listing says so, with the day', (tester) async {
    final assistant = _FakeAssistant();
    await _pump(tester, assistant);

    await tester.tap(find.text('Rooms under 3000 near Cairo University'));
    await tester.pump();
    assistant.next.complete(AssistantReply.fromMap(const {
      'text': 'I found 2 places.',
      'listings': [
        {'id': 'a', 'title': 'Nile View Flat', 'monthlyRent': 3000, 'inspectedOn': '2026-11-20'},
        {'id': 'b', 'title': 'Garden Studio', 'monthlyRent': 2800, 'inspectedOn': ''},
      ],
    }));
    await tester.pumpAndSettle();

    expect(find.byType(InspectedBadge), findsOneWidget);
    expect(find.text('Inspected 11/20/2026'), findsOneWidget);
  });

  testWidgets('blank messages are not sent, and a failure is explained', (tester) async {
    final assistant = _FakeAssistant();
    await _pump(tester, assistant);

    await tester.enterText(find.byType(EditableText), '   ');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    expect(assistant.asked, isEmpty);

    await tester.enterText(find.byType(EditableText), 'cheap rooms');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    assistant.next.completeError(const AppFailure('busy', code: FailureCodes.assistantBusy));
    await tester.pumpAndSettle();

    expect(find.text('cheap rooms'), findsOneWidget);
    expect(find.text('Too many messages. Try again in a few minutes.'), findsOneWidget);
  });
}
