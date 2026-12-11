import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Keys whose Arabic value may stay in Latin script: the language name shown inside the Arabic app, and the
/// example address formats. Anything else must contain Arabic letters.
const _latinAllowList = {
  'languageToggleEnglish',
  'authEmailHint',
  'authEmailHintLandlord',
};

final _arabicLetter = RegExp(r'[\u0600-\u06FF]');
final _latinLetter = RegExp(r'[A-Za-z]');
final _placeholder = RegExp(r'\{\w+\}');

Map<String, dynamic> _readArb(String fileName) =>
    jsonDecode(File('lib/src/l10n/$fileName').readAsStringSync()) as Map<String, dynamic>;

/// True when [value] has Latin words and no Arabic letters at all.
bool _hasStrayLatin(String value) {
  final words = value.replaceAll(_placeholder, '');
  return _latinLetter.hasMatch(words) && !_arabicLetter.hasMatch(words);
}

Set<String> _messageKeys(Map<String, dynamic> arb) => arb.keys.where((k) => !k.startsWith('@')).toSet();

void main() {
  final en = _readArb('app_en.arb');
  final ar = _readArb('app_ar.arb');

  test('app_en.arb and app_ar.arb have identical key sets', () {
    expect(_messageKeys(ar), _messageKeys(en));
  });

  test('every Arabic value with words contains Arabic letters unless it is on the allow-list', () {
    // Placeholders such as {property} are not words, so a value made only of placeholders and punctuation passes.
    final stray = [
      for (final key in _messageKeys(ar))
        if (_hasStrayLatin('${ar[key]}') && !_latinAllowList.contains(key)) key,
    ];
    expect(stray, isEmpty);
  });

  test('the allow-list names only keys that exist', () {
    expect(_latinAllowList.difference(_messageKeys(ar)), isEmpty);
  });

  test('the privacy text says what is measured and kept: reply times and reports on requests', () {
    for (final (arb, replyTime, requestReport) in [
      (en, 'reply time', 'visit or move-in request'),
      (ar, 'وقت الرد', 'طلب زيارة أو انتقال'),
    ]) {
      final text = [for (var i = 1; i <= 6; i++) '${arb['legalPrivacy$i']}'].join(' ');
      expect(text, contains(replyTime));
      expect(text, contains(requestReport));
    }
  });

  test('every English message is non-empty and every Arabic message is non-empty', () {
    for (final key in _messageKeys(en)) {
      expect('${en[key]}'.trim(), isNotEmpty, reason: key);
      expect('${ar[key]}'.trim(), isNotEmpty, reason: key);
    }
  });
}
