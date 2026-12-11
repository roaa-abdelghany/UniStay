import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_mobile/screens/filters_screen.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';

/// Latin words that may appear on the Arabic screens: the brand, the currency code and the language name.
const _allowedLatin = ['UniStay', 'EGP', 'English'];

final _latinWord = RegExp(r'[A-Za-z]{2,}');

void main() {
  testWidgets('the filters screen in Arabic shows no stray English', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.light,
        home: BlocProvider<SearchCubit>(create: (_) => SearchCubit(), child: const FiltersScreen()),
      ),
    );
    await tester.pump();

    expect(find.text('تصفية'), findsOneWidget);

    // Every text a user can read: text widgets and tooltips.
    final texts = <String>[
      for (final w in tester.widgetList<Text>(find.byType(Text))) if (w.data != null) w.data!,
      for (final w in tester.widgetList<Tooltip>(find.byType(Tooltip))) if (w.message != null) w.message!,
    ];
    final stray = <String>[];
    for (final text in texts) {
      var rest = text;
      for (final allowed in _allowedLatin) {
        rest = rest.replaceAll(allowed, '');
      }
      stray.addAll(_latinWord.allMatches(rest).map((m) => m.group(0)!));
    }
    expect(stray, isEmpty);
  });
}
