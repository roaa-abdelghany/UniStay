// Text that people wrote (titles, descriptions, reviews, messages, notes, names) is laid out in
// its own direction, whatever the app's language, so that punctuation stays on its own side.
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' as intl;

/// The direction [text] reads in, going by its own words (intl's estimate), or null when it has
/// nothing to go by (empty, or symbols only).
TextDirection? userTextDirection(String text) => switch (intl.Bidi.estimateDirectionOfText(text)) {
      intl.TextDirection.RTL => TextDirection.rtl,
      intl.TextDirection.LTR => TextDirection.ltr,
      _ => null,
    };

/// [text] for putting inside a translated sentence of a layout that reads [around]: each line that
/// reads the other way is wrapped in Unicode isolate marks. Other lines are returned unchanged.
String isolateUserText(String text, TextDirection around) => text.split('\n').map((line) {
      final own = userTextDirection(line);
      if (own == null || own == around) return line;
      // Left-to-right or right-to-left isolate, closed by "pop directional isolate".
      return '${own == TextDirection.ltr ? '\u2066' : '\u2067'}$line\u2069';
    }).join('\n');

extension UserTextContext on BuildContext {
  /// [isolateUserText] for the direction of the layout here.
  String inSentence(String userText) => isolateUserText(userText, Directionality.of(this));
}

/// A [Text] for what a person wrote: it reads in its own direction and stays on the side where the
/// surrounding layout starts.
class UserText extends StatelessWidget {
  const UserText(this.text, {super.key, this.style, this.maxLines, this.overflow, this.textAlign});

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;

  /// [TextAlign.start] and [TextAlign.end] are those of the surrounding layout.
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final around = Directionality.of(context);
    final (start, end) =
        around == TextDirection.rtl ? (TextAlign.right, TextAlign.left) : (TextAlign.left, TextAlign.right);
    return Text(
      text,
      style: style,
      maxLines: maxLines,
      overflow: overflow,
      textDirection: userTextDirection(text) ?? around,
      textAlign: switch (textAlign ?? DefaultTextStyle.of(context).textAlign ?? TextAlign.start) {
        TextAlign.start => start,
        TextAlign.end => end,
        final other => other,
      },
    );
  }
}
