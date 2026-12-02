import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// The boxes as text, an empty one as '_', followed by the current box (1 to 6).
String show(CodeEntry e) => '${e.slots.map((s) => s.isEmpty ? '_' : s).join()} @${e.cursor + 1}';

/// Types [text] one key at a time.
CodeEntry typed(String text, [CodeEntry from = const CodeEntry.empty()]) =>
    text.split('').fold(from, (e, c) => e.insert(c).$1);

void main() {
  group('reading a text', () {
    test('digits of any script count, and nothing else does', () {
      expect(codeDigits('12ab-3 4'), '1234');
      expect(codeDigits('١٢٣٤٥٦'), '123456'); // Arabic-Indic
      expect(codeDigits('۱۲۳۴۵۶'), '123456'); // Persian
      expect(codeDigits('１２３４５６'), '123456'); // full width
      expect(codeDigits('abc !? \u200B'), '');
      // Roman numerals, superscripts and the like are no digits.
      expect(codeDigits('²Ⅳ①'), '');
    });

    for (final (text, code) in const [
      ('123456', '123456'),
      ('123 456', '123456'),
      ('123-456', '123456'),
      ('123 - 456', '123456'),
      ('123\u2013456', '123456'), // en dash
      ('123 456', '123456'), // no-break space
      ('1 2 3 4 5 6', '123456'),
      ('12-34-56', '123456'),
      (' 123456\n', '123456'),
      ('123\n456', '123456'),
      ('Your code is 123456', '123456'),
      ('Your code is 123456.', '123456'),
      ('Your code is: 123 456, it works for 10 minutes.', '123456'),
      ('123456 is your UniStay code', '123456'),
      ('G-123456', '123456'),
      ('Code:\n123456\n10 minutes', '123456'),
      ('123456 10', '123456'),
      ('code 123456. Again: 123 456', '123456'),
      ('رمزك هو ١٢٣ ٤٥٦، صالح ١٠ دقائق', '123456'),
      // Direction marks copied along with right-to-left text.
      ('\u200F\u2067123\u200E456\u2069', '123456'),
    ]) {
      test('${text.replaceAll('\n', r'\n')} holds one code', () => expect(codesIn(text), {code}));
    }

    for (final text in const [
      '',
      'no digits',
      '12345',
      '1234567',
      '123456789012',
      '01012345678',
      '123 456 789',
      '12:34:56',
      '123.456',
      '12 words 3456',
      '123456123456',
    ]) {
      test('"$text" holds none', () => expect(codesIn(text), isEmpty));
    }

    test('two different codes are both found', () {
      expect(codesIn('old 111111, new 222222'), {'111111', '222222'});
    });
  });

  group('typing', () {
    test('moves on box by box', () {
      var e = const CodeEntry.empty();
      expect(show(e), '______ @1');
      e = typed('12', e);
      expect(show(e), '12____ @3');
      expect(e.isComplete, isFalse);
      e = typed('3456', e);
      expect(show(e), '123456 @6');
      expect(e.isComplete, isTrue);
      expect(e.code, '123456');
    });

    test('a seventh digit replaces the last', () => expect(show(typed('1234567')), '123457 @6'));

    test('ignores what is no digit', () {
      final e = typed('1');
      final (next, outcome) = e.insert('x');
      expect(outcome, CodeInsert.nothing);
      expect(next, same(e));
    });

    test('takes Arabic digits', () => expect(show(typed('٤٢')), '42____ @3'));
  });

  group('backspace', () {
    test('empties the box before the empty current one, and goes back', () {
      var e = typed('123').backspace();
      expect(show(e), '12____ @3');
      e = e.backspace();
      expect(show(e), '1_____ @2');
      e = e.backspace().backspace().backspace();
      expect(show(e), '______ @1');
    });

    test('on a full code empties the last box first', () {
      var e = typed('123456').backspace();
      expect(show(e), '12345_ @6');
      e = e.backspace();
      expect(show(e), '1234__ @5');
    });

    test('on a tapped box empties that box, then goes back', () {
      var e = typed('123456').select(2).backspace();
      expect(show(e), '12_456 @3');
      e = e.backspace();
      expect(show(e), '1__456 @2');
    });
  });

  group('tapping a box', () {
    test('corrects it and moves on', () {
      final e = typed('123456').select(1).insert('9').$1;
      expect(show(e), '193456 @3');
      expect(e.isComplete, isTrue);
    });

    test('a skipped box is returned to from the end', () {
      var e = typed('1').select(3);
      e = typed('456', e);
      expect(show(e), '1__456 @2');
      e = typed('23', e);
      expect(show(e), '123456 @4');
      expect(e.isComplete, isTrue);
    });

    test('stays within the boxes', () {
      expect(const CodeEntry.empty().select(-3).active, 0);
      expect(const CodeEntry.empty().select(9).active, 5);
    });
  });

  group('pasting', () {
    for (final text in const ['654321', '654 321', '654-321', 'Your code is 654321']) {
      test('a full code "$text" fills every box from the first, whatever was typed', () {
        for (final before in [
          const CodeEntry.empty(),
          typed('123'),
          typed('12345'),
          typed('123456'),
          typed('123').select(5),
          typed('123456').select(2),
          typed('123456').reject(),
        ]) {
          final (e, outcome) = before.insert(text);
          expect(outcome, CodeInsert.code);
          expect(show(e), '654321 @6');
        }
      });
    }

    test('the remaining three after three typed digits carry on', () {
      final (e, outcome) = typed('123').insert('456');
      expect(outcome, CodeInsert.digits);
      expect(show(e), '123456 @6');
      expect(e.isComplete, isTrue);
    });

    test('fewer digits fill from the current box onwards', () {
      expect(show(typed('12').insert('34').$1), '1234__ @5');
      expect(show(const CodeEntry.empty().insert('12 3').$1), '123___ @4');
      expect(show(typed('123456').select(1).insert('99').$1), '199456 @4');
      expect(show(const CodeEntry.empty().select(3).insert('45').$1), '___45_ @6');
    });

    test('digits past the sixth box are dropped', () {
      expect(show(typed('1234').insert('5678').$1), '123456 @6');
      expect(show(const CodeEntry.empty().insert('1234567').$1), '123456 @6');
      expect(show(const CodeEntry.empty().insert('123456123456').$1), '123456 @6');
      expect(show(typed('123').insert('4567890').$1), '123456 @6');
    });

    test('two different codes change nothing', () {
      final before = typed('12');
      final (e, outcome) = before.insert('111111 or 222222');
      expect(outcome, CodeInsert.severalCodes);
      expect(e, same(before));
    });

    test('a text without digits changes nothing', () {
      final before = typed('12');
      for (final text in ['', 'hello', '  - ']) {
        final (e, outcome) = before.insert(text);
        expect(outcome, CodeInsert.nothing);
        expect(e, same(before));
      }
    });
  });

  group('a refused code', () {
    final refused = typed('111111').reject();

    test('stays to be seen, with the first box current', () {
      expect(show(refused), '111111 @1');
      expect(refused.rejected, isTrue);
    });

    test('a digit typed starts a new one', () {
      final e = typed('2', refused);
      expect(show(e), '2_____ @2');
      expect(e.rejected, isFalse);
      expect(e.isComplete, isFalse);
    });

    test('a tapped box is corrected alone', () {
      final e = refused.select(3).insert('2').$1;
      expect(show(e), '111211 @5');
      expect(e.rejected, isFalse);
    });

    test('backspace takes the last digit', () => expect(show(refused.backspace()), '11111_ @6'));

    test('a pasted part starts from the first box', () {
      expect(show(refused.insert('234').$1), '234___ @4');
    });
  });

  group('the server\'s answers', () {
    test('of a send are read, the test code only where asked for', () {
      final map = <String, dynamic>{'status': 'sent', 'retryAfter': 60, 'testCode': '123456', 'existing': true};
      final live = EmailCodeSend.fromMap(map)!;
      expect(live.status, EmailCodeSendStatus.sent);
      expect(live.retryAfter, const Duration(seconds: 60));
      expect(live.existing, isTrue);
      expect(live.testCode, isNull);
      expect(EmailCodeSend.fromMap(map, withTestCode: true)!.testCode, '123456');
      final wait = EmailCodeSend.fromMap(const {'status': 'wait', 'retryAfter': -5, 'hasCode': true})!;
      expect((wait.status, wait.retryAfter, wait.hasCode), (EmailCodeSendStatus.wait, Duration.zero, true));
      expect(EmailCodeSend.fromMap(const {'status': 'nonsense'}), isNull);
      expect(EmailCodeSend.fromMap(const {}), isNull);
    });

    test('of a check are read', () {
      final wrong = EmailCodeCheck.fromMap(const {'status': 'wrong', 'triesLeft': 3})!;
      expect((wrong.status, wrong.triesLeft), (EmailCodeCheckStatus.wrong, 3));
      expect(EmailCodeCheck.fromMap(const {'status': 'tooMany'})!.status, EmailCodeCheckStatus.tooMany);
      expect(EmailCodeCheck.fromMap(const {'status': 'sent'}), isNull);
    });
  });
}
