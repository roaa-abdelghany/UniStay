import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';

void main() {
  test('an empty name (a deleted account) reads as "Deleted user"', () {
    final en = lookupAppLocalizations(const Locale('en'));
    expect(personNameText(en, ''), 'Deleted user');
    expect(personNameText(en, '   '), 'Deleted user');
    expect(personNameText(en, 'Sara Adel'), 'Sara Adel');
  });

  test('the Arabic text is used in the Arabic app', () {
    final ar = lookupAppLocalizations(const Locale('ar'));
    expect(personNameText(ar, ''), ar.deletedUser);
    expect(ar.deletedUser, isNot(equals('Deleted user')));
  });
}
