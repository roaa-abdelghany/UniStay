import 'text_tokens.dart';

// The six boxes of the email verification code: what typing, pasting, backspace and tapping a box
// do to them. Everything that arrives as text goes through [CodeEntry.insert], however it arrived
// (a key, a paste, autofill): one digit is typing, more is a paste.

/// What a piece of text did to the boxes.
enum CodeInsert {
  /// It holds one six-digit code, which now fills every box.
  code,

  /// Its digits were put from the current box onwards.
  digits,

  /// It holds more than one six-digit code: nothing changed, since either would be a guess.
  severalCodes,

  /// It holds no digit: nothing changed.
  nothing,
}

/// Marks that travel inside copied right-to-left text and mean nothing: direction marks and
/// isolates, zero-width characters and the soft hyphen.
final RegExp _invisible = RegExp(r'[\u00AD\u061C\u200B-\u200F\u202A-\u202E\u2060\u2066-\u2069\uFEFF]');

/// Digits with nothing but spaces (line ends included) and dashes between them.
final RegExp _run = RegExp(r'[0-9](?:[\s\-\u2010-\u2015\u2212\uFE58\uFE63\uFF0D]*[0-9])*');
final RegExp _group = RegExp(r'[0-9]+');
final RegExp _fullwidthDigit = RegExp(r'[\uFF10-\uFF19]');
final RegExp _notDigit = RegExp(r'[^0-9]');

/// [text] with Arabic, Persian and full-width digits written as 0 to 9, and without invisible marks.
String _plainDigits(String text) => westernDigits(text.replaceAll(_invisible, ''))
    .replaceAllMapped(_fullwidthDigit, (m) => '${m[0]!.codeUnitAt(0) - 0xFF10}');

/// The digits of [text], in order; Arabic digits count and everything else is ignored.
String codeDigits(String text) => _plainDigits(text).replaceAll(_notDigit, '');

/// The different six-digit codes written in [text]: `123456`, `123 456` or `12-34-56`, with any
/// words around them. A longer number is none.
Set<String> codesIn(String text) {
  final found = <String>{};
  for (final run in _run.allMatches(_plainDigits(text))) {
    final groups = [for (final g in _group.allMatches(run[0]!)) g[0]!];
    final whole = groups.join();
    if (whole.length == CodeEntry.length) {
      found.add(whole);
    } else {
      // "123456 10": a code written beside another number.
      found.addAll(groups.where((g) => g.length == CodeEntry.length));
    }
  }
  return found;
}

/// The six boxes and the one that takes the next digit.
class CodeEntry {
  const CodeEntry._(this.slots, this.active, this.rejected);

  /// Six empty boxes.
  const CodeEntry.empty() : this._(const ['', '', '', '', '', ''], 0, false);

  static const length = 6;

  /// The digit in each box, or '' for an empty one.
  final List<String> slots;

  /// The box that takes the next digit.
  final int active;

  /// The code in the boxes was refused. It stays to be looked at and corrected (tap a box, or
  /// backspace), and a digit typed without doing so starts a new code.
  final bool rejected;

  /// The box shown as current: the first one when typing would start over.
  int get cursor => rejected ? 0 : active;

  int get filled => slots.where((s) => s.isNotEmpty).length;

  bool get isEmpty => filled == 0;

  bool get isComplete => filled == length;

  /// The digits typed so far; the whole code when [isComplete].
  String get code => slots.join();

  /// Puts the digits of [text] into the boxes. A text holding exactly one six-digit code fills all
  /// of them from the first, whatever was there. Otherwise its digits go in from the current box
  /// onwards, and those past the last box are dropped.
  (CodeEntry, CodeInsert) insert(String text) {
    final digits = codeDigits(text);
    if (digits.isEmpty) return (this, CodeInsert.nothing);
    final codes = codesIn(text);
    if (codes.length > 1) return (this, CodeInsert.severalCodes);
    if (codes.length == 1) {
      return (CodeEntry._(List.unmodifiable(codes.single.split('')), length - 1, false), CodeInsert.code);
    }
    final next = rejected ? List.filled(length, '') : [...slots];
    var at = cursor;
    for (var i = 0; i < digits.length && at < length; i++) {
      next[at++] = digits[i];
    }
    if (at >= length) {
      // Past the end: back to a box still empty, if one was skipped, else stay on the last.
      final gap = next.indexOf('');
      at = gap < 0 ? length - 1 : gap;
    }
    return (CodeEntry._(List.unmodifiable(next), at, false), CodeInsert.digits);
  }

  /// Empties the current box; when it is empty already, goes back one and empties that.
  CodeEntry backspace() {
    var at = active;
    if (slots[at].isEmpty) {
      if (at == 0) return CodeEntry._(slots, 0, false);
      at--;
    }
    final next = [...slots]..[at] = '';
    return CodeEntry._(List.unmodifiable(next), at, false);
  }

  /// Moves to a box, to type or to correct it.
  CodeEntry select(int index) => CodeEntry._(slots, index.clamp(0, length - 1), false);

  /// The code was refused (see [rejected]).
  CodeEntry reject() => CodeEntry._(slots, length - 1, true);
}
