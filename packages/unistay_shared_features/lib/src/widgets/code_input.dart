import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// How the boxes of a [CodeInput] look.
enum CodeTone { normal, wrong }

/// A change the person made to the boxes of a [CodeInput].
typedef CodeEdit = ({
  /// What the text that arrived did; null for a backspace.
  CodeInsert? insert,

  /// Whether a digit in some box is now different.
  bool changed,

  /// Whether it came from "Paste", rather than the keyboard.
  bool pasted,
});

/// Six boxes for a code, written left to right in every language.
///
/// The boxes are only drawn. One invisible text field lies behind them and takes everything that is
/// typed, pasted (keyboard, long press, Ctrl+V) or autofilled, so that a paste can never end up in
/// one box. The field always holds a single invisible character: whatever arrives beside it, or its
/// removal, is passed to [CodeEntry], which decides what the boxes then hold.
class CodeInput extends StatefulWidget {
  const CodeInput({
    super.key,
    required this.controller,
    required this.onEdit,
    required this.onClipboardFailed,
    this.onSubmit,
    this.enabled = true,
    this.tone = CodeTone.normal,
    this.shakes = 0,
    this.entrance,
    this.autofocus = true,
    this.status,
  });

  /// The boxes' content. The owner may set it, for example to empty them.
  final ValueNotifier<CodeEntry> controller;

  /// Called after the person changed something, with [controller] already updated.
  final ValueChanged<CodeEdit> onEdit;

  /// The clipboard could not be read (a browser may refuse it).
  final VoidCallback onClipboardFailed;

  /// The keyboard's "done" or the Enter key.
  final VoidCallback? onSubmit;

  /// Whether edits are taken. The keyboard stays open either way.
  final bool enabled;
  final CodeTone tone;

  /// Raising it shakes the boxes once.
  final int shakes;

  /// The screen's entrance, over which the boxes arrive one after another.
  final Animation<double>? entrance;
  final bool autofocus;

  /// What is going on with the code, shown right under the boxes so that it is seen with them.
  final Widget? status;

  /// The character the hidden field rests on, so that a backspace has something to remove.
  static const rest = '\u200B';

  /// The delay between one digit and the next when several arrive together.
  static const cascadeStep = Duration(milliseconds: 40);
  static const popDuration = Duration(milliseconds: 180);
  static const shakeDuration = Duration(milliseconds: 300);

  @override
  State<CodeInput> createState() => _CodeInputState();
}

class _CodeInputState extends State<CodeInput> with SingleTickerProviderStateMixin {
  static const _restValue = TextEditingValue(
    text: CodeInput.rest,
    selection: TextSelection.collapsed(offset: 1),
  );

  final _field = TextEditingController.fromValue(_restValue);
  final _focus = FocusNode(debugLabel: 'code');
  final _editable = GlobalKey<EditableTextState>();
  final _menu = ContextMenuController();
  late final _formatter = _RestingFormatter(_fromField);
  late final AnimationController _shake =
      AnimationController(vsync: this, duration: CodeInput.shakeDuration);

  /// The digits the boxes last showed, and for each box how often it got a new one and after which
  /// delay it should appear.
  late List<String> _shown;
  final _pops = List.filled(CodeEntry.length, 0);
  final _delays = List.filled(CodeEntry.length, 0);

  @override
  void initState() {
    super.initState();
    _shown = widget.controller.value.slots;
    widget.controller.addListener(_changed);
    _focus.addListener(_redraw);
    _field.addListener(_keepCursorAtEnd);
  }

  @override
  void didUpdateWidget(covariant CodeInput old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
      _changed();
    }
    if (widget.shakes > old.shakes && !reduceMotionOf(context)) _shake.forward(from: 0);
    if (!widget.enabled && old.enabled) _menu.remove();
  }

  @override
  void dispose() {
    _menu.remove();
    widget.controller.removeListener(_changed);
    _shake.dispose();
    _field.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _redraw() {
    if (mounted) setState(() {});
  }

  /// New digits appear one after another, in box order.
  void _changed() {
    final slots = widget.controller.value.slots;
    var order = 0;
    for (var i = 0; i < CodeEntry.length; i++) {
      if (slots[i] != _shown[i] && slots[i].isNotEmpty) {
        _pops[i]++;
        _delays[i] = order++;
      }
    }
    _shown = slots;
    _redraw();
  }

  /// A cursor moved before the resting character would leave a backspace nothing to remove.
  void _keepCursorAtEnd() {
    final value = _field.value;
    final selection = value.selection;
    if (selection.isValid && selection.isCollapsed && selection.end != value.text.length) {
      _field.selection = TextSelection.collapsed(offset: value.text.length);
    }
  }

  /// The field changed: [removed] was replaced by [inserted].
  void _fromField(String removed, String inserted) {
    if (!widget.enabled) return;
    _menu.remove();
    final before = widget.controller.value;
    var entry = before;
    final removedDigits = codeDigits(removed).length;
    final text = inserted.replaceAll(CodeInput.rest, '');
    CodeInsert? outcome;
    if (text.isEmpty) {
      if (removed.isEmpty) return;
      for (var i = 0; i < math.max(1, removedDigits); i++) {
        entry = entry.backspace();
      }
    } else {
      // A keyboard that rewrites what it has just typed takes those digits back first.
      for (var i = 0; i < removedDigits; i++) {
        entry = entry.backspace();
      }
      (entry, outcome) = entry.insert(text);
      // Letters and signs from a keyboard are simply ignored.
      if (outcome == CodeInsert.nothing && text.runes.length == 1) return;
    }
    _apply(before, entry, outcome, pasted: false);
  }

  void _apply(CodeEntry before, CodeEntry entry, CodeInsert? outcome, {required bool pasted}) {
    final changed = entry.code != before.code || !_same(entry.slots, before.slots);
    widget.controller.value = entry;
    widget.onEdit((insert: outcome, changed: changed, pasted: pasted));
  }

  static bool _same(List<String> a, List<String> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<void> _paste() async {
    _menu.remove();
    if (!widget.enabled) return;
    final String? text;
    try {
      text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } catch (_) {
      if (mounted) widget.onClipboardFailed();
      return;
    }
    if (!mounted || !widget.enabled) return;
    final before = widget.controller.value;
    final (entry, outcome) = before.insert(text ?? '');
    _apply(before, entry, outcome, pasted: true);
  }

  void _openKeyboard() {
    final editable = _editable.currentState;
    if (editable != null) {
      editable.requestKeyboard();
    } else {
      _focus.requestFocus();
    }
  }

  void _tap(int index) {
    _menu.remove();
    _openKeyboard();
    if (widget.enabled) widget.controller.value = widget.controller.value.select(index);
  }

  void _showMenu(int index, Offset at) {
    if (!widget.enabled) return;
    _tap(index);
    HapticFeedback.selectionClick();
    _menu.show(
      context: context,
      contextMenuBuilder: (_) => TextFieldTapRegion(
        child: TapRegion(
          onTapOutside: (_) => _menu.remove(),
          child: AdaptiveTextSelectionToolbar.buttonItems(
            anchors: TextSelectionToolbarAnchors(primaryAnchor: at),
            buttonItems: [ContextMenuButtonItem(type: ContextMenuButtonType.paste, onPressed: _paste)],
          ),
        ),
      ),
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final entry = widget.controller.value;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) {
      widget.onSubmit?.call();
      return KeyEventResult.handled;
    }
    final int? to = key == LogicalKeyboardKey.arrowLeft
        ? entry.cursor - 1
        : key == LogicalKeyboardKey.arrowRight
            ? entry.cursor + 1
            : key == LogicalKeyboardKey.home
                ? 0
                : key == LogicalKeyboardKey.end
                    ? CodeEntry.length - 1
                    : null;
    if (to == null) return KeyEventResult.ignored;
    if (widget.enabled) widget.controller.value = entry.select(to);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final entry = widget.controller.value;
    final still = reduceMotionOf(context);
    // The digits grow with the text size, only as far as six boxes allow.
    final scale = (MediaQuery.textScalerOf(context).scale(24) / 24).clamp(1.0, 1.35);
    final height = 58.0 * scale;

    return TextFieldTapRegion(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _shake,
            builder: (_, child) {
              final t = _shake.value;
              final dx = t == 0 || t == 1 ? 0.0 : math.sin(t * math.pi * 5) * 10 * (1 - t);
              return Transform.translate(offset: Offset(dx, 0), child: child);
            },
            // A code reads left to right in Arabic too.
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 384),
                child: SizedBox(
                  height: height + 8,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        // One thing to a screen reader: the field, named after what the boxes
                        // hold. Its own value stays the field's (the resting character), which a
                        // browser's screen reader mode edits.
                        child: MergeSemantics(
                          child: Semantics(
                            label: [
                              l.emailCodeBoxesLabel(entry.filled),
                              if (!entry.isEmpty) entry.slots.where((s) => s.isNotEmpty).join(' '),
                            ].join(', '),
                            hint: l.emailCodeBoxesHint,
                            onTap: _openKeyboard,
                            onPaste: widget.enabled ? _paste : null,
                            child: Focus(
                              canRequestFocus: false,
                              skipTraversal: true,
                              onKeyEvent: _onKey,
                              child: EditableText(
                                key: _editable,
                                controller: _field,
                                focusNode: _focus,
                                autofocus: widget.autofocus,
                                style: const TextStyle(fontSize: 16, color: Colors.transparent),
                                cursorColor: Colors.transparent,
                                backgroundCursorColor: Colors.transparent,
                                selectionColor: Colors.transparent,
                                showCursor: false,
                                showSelectionHandles: false,
                                rendererIgnoresPointer: true,
                                keyboardType: TextInputType.number,
                                textInputAction: TextInputAction.done,
                                keyboardAppearance: Theme.of(context).brightness,
                              // Room for the boxes, the bar and "Paste" above the keyboard.
                              scrollPadding: EdgeInsets.fromLTRB(20, 20, 20, height + 80),
                                autocorrect: false,
                                enableSuggestions: false,
                                // More than one line, so that a pasted line break is not removed and
                                // two numbers joined before they are read.
                                minLines: 1,
                                maxLines: 2,
                                autofillHints: const [AutofillHints.oneTimeCode],
                                inputFormatters: [_formatter],
                                // Keeps the keyboard open on "done".
                                onEditingComplete: () => widget.onSubmit?.call(),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: ExcludeSemantics(
                          child: Row(
                            children: [
                              for (var i = 0; i < CodeEntry.length; i++)
                                Expanded(
                                  // The gaps belong to the boxes: each is touched across its share.
                                  child: GestureDetector(
                                    key: Key('code-box-$i'),
                                    behavior: HitTestBehavior.opaque,
                                    excludeFromSemantics: true,
                                    onTap: () => _tap(i),
                                    onLongPressStart: (d) => _showMenu(i, d.globalPosition),
                                    onSecondaryTapUp: (d) => _showMenu(i, d.globalPosition),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
                                      child: _Arrive(
                                        entrance: widget.entrance,
                                        order: i,
                                        child: _CodeBox(
                                          digit: entry.slots[i],
                                          index: i,
                                          active: widget.enabled && _focus.hasFocus && entry.cursor == i,
                                          tone: widget.tone,
                                          enabled: widget.enabled,
                                          pop: _pops[i],
                                          delay: CodeInput.cascadeStep * _delays[i],
                                          still: still,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          // How far along the code is.
          ExcludeSemantics(
            child: _Progress(filled: entry.filled, wrong: widget.tone == CodeTone.wrong, still: still),
          ),
          if (widget.status != null) widget.status!,
          const SizedBox(height: 4),
          TextButton.icon(
            key: const Key('code-paste'),
            onPressed: widget.enabled ? _paste : null,
            style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: p.primaryText),
            icon: const Icon(Icons.content_paste_rounded, size: 18),
            label: Text(l.emailCodePaste,
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

/// A slim bar that grows with each digit, red for a refused code.
class _Progress extends StatelessWidget {
  const _Progress({required this.filled, required this.wrong, required this.still});

  final int filled;
  final bool wrong;
  final bool still;

  @override
  Widget build(BuildContext context) {
    final duration = still ? Duration.zero : const Duration(milliseconds: 300);
    final color = wrong ? AppColors.rose500 : AppColors.primary;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 220),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: ColoredBox(
          color: context.palette.borderStrong,
          child: SizedBox(
            height: 5,
            width: double.infinity,
            // From the left, as the boxes fill.
            child: Align(
              alignment: Alignment.centerLeft,
              child: AnimatedFractionallySizedBox(
                key: const Key('code-progress'),
                duration: duration,
                curve: Curves.easeOutCubic,
                alignment: Alignment.centerLeft,
                widthFactor: filled / CodeEntry.length,
                heightFactor: 1,
                child: AnimatedContainer(duration: duration, color: color),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Reports what each change put into or took out of the resting field, then puts it back to rest.
class _RestingFormatter extends TextInputFormatter {
  _RestingFormatter(this.onChange);

  final void Function(String removed, String inserted) onChange;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final (removed, inserted) = textChange(oldValue, newValue.text);
    if (removed.isNotEmpty || inserted.isNotEmpty) onChange(removed, inserted);
    // While a keyboard is still composing a word it is left alone, or it would send it again; the
    // next change is then read against it.
    final composing = newValue.composing.isValid && !newValue.composing.isCollapsed;
    return composing ? newValue : _CodeInputState._restValue;
  }
}

/// What turned the text of [old] into [text]: the part taken out and the part put in. A formatter
/// sees the whole new text, not what was pasted into it.
@visibleForTesting
(String removed, String inserted) textChange(TextEditingValue old, String text) {
  final before = old.text;
  if (before == text) return ('', '');
  // A paste or a key replaces the selection (or goes in at the cursor).
  final selection = old.selection;
  if (selection.isValid && selection.end <= before.length) {
    final head = before.substring(0, selection.start);
    final tail = before.substring(selection.end);
    if (text.length >= head.length + tail.length && text.startsWith(head) && text.endsWith(tail)) {
      return (
        before.substring(selection.start, selection.end),
        text.substring(head.length, text.length - tail.length),
      );
    }
  }
  // Anything else (a deletion, autofill replacing it all): what the two do not share.
  final shortest = math.min(before.length, text.length);
  var start = 0;
  while (start < shortest && before.codeUnitAt(start) == text.codeUnitAt(start)) {
    start++;
  }
  var end = 0;
  while (end < shortest - start &&
      before.codeUnitAt(before.length - 1 - end) == text.codeUnitAt(text.length - 1 - end)) {
    end++;
  }
  return (before.substring(start, before.length - end), text.substring(start, text.length - end));
}

/// One box arriving as the screen opens, a little after the one before it.
class _Arrive extends StatelessWidget {
  const _Arrive({required this.entrance, required this.order, required this.child});

  final Animation<double>? entrance;
  final int order;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final entrance = this.entrance;
    if (entrance == null) return child;
    final start = 0.25 + order * 0.07;
    final curve = Interval(start, math.min(1, start + 0.4), curve: Curves.easeOutCubic);
    return AnimatedBuilder(
      animation: entrance,
      builder: (_, child) {
        final t = curve.transform(entrance.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(offset: Offset(0, 14 * (1 - t)), child: child),
        );
      },
      child: child,
    );
  }
}

class _CodeBox extends StatefulWidget {
  const _CodeBox({
    required this.digit,
    required this.index,
    required this.active,
    required this.tone,
    required this.enabled,
    required this.pop,
    required this.delay,
    required this.still,
  });

  final String digit;
  final int index;
  final bool active;
  final CodeTone tone;
  final bool enabled;

  /// Rises with each new digit, which then appears after [delay].
  final int pop;
  final Duration delay;
  final bool still;

  @override
  State<_CodeBox> createState() => _CodeBoxState();
}

class _CodeBoxState extends State<_CodeBox> with TickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(vsync: this, value: 1);
  var _from = 0.0;

  /// The current box's glow, breathing.
  late final AnimationController _glow =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  void _breathe() {
    if (widget.active && !widget.still) {
      if (!_glow.isAnimating) _glow.repeat(reverse: true);
    } else {
      _glow
        ..stop()
        ..value = 0;
    }
  }

  @override
  void initState() {
    super.initState();
    _breathe();
  }

  @override
  void didUpdateWidget(covariant _CodeBox old) {
    super.didUpdateWidget(old);
    _breathe();
    if (widget.still) {
      _pop.value = 1;
    } else if (widget.pop != old.pop) {
      final total = widget.delay + CodeInput.popDuration;
      _from = widget.delay.inMicroseconds / total.inMicroseconds;
      _pop
        ..duration = total
        ..forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pop.dispose();
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dark = context.isDark;
    final wrong = widget.tone == CodeTone.wrong;
    final filled = widget.digit.isNotEmpty;
    final border = widget.active
        ? AppColors.primary
        : wrong
            ? (dark ? AppColors.rose500 : AppColors.rose600)
            : filled
                ? (dark ? AppColors.blue400 : AppColors.primary).withValues(alpha: 0.55)
                : p.borderStrong;
    final background = wrong
        ? p.dangerSoft
        : filled
            ? p.primarySoft
            : p.surfaceMuted;
    final duration = widget.still ? Duration.zero : const Duration(milliseconds: 200);
    final box = AnimatedContainer(
      key: Key('code-cell-${widget.index}'),
      duration: duration,
      curve: Curves.easeOut,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border, width: widget.active ? 2 : 1.5),
      ),
      child: Stack(
        // The whole box, so that the bar lies under the digit and not across it.
        fit: StackFit.expand,
        alignment: Alignment.center,
        children: [
          if (filled)
            AnimatedBuilder(
              animation: _pop,
              builder: (_, child) {
                final t = _pop.value >= 1 || _from >= 1
                    ? 1.0
                    : ((_pop.value - _from) / (1 - _from)).clamp(0.0, 1.0);
                return Opacity(
                  key: Key('code-pop-${widget.index}'),
                  opacity: Curves.easeOut.transform(t),
                  child: Transform.scale(scale: 0.4 + 0.6 * Curves.easeOutBack.transform(t), child: child),
                );
              },
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.35,
                  child: Text(
                    widget.digit,
                    key: Key('code-digit-${widget.index}'),
                    style: TextStyle(
                      fontSize: 24,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: wrong ? p.dangerText : p.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
          if (widget.active)
            // Under a digit, a bar shows that the next one replaces it.
            filled
                ? const PositionedDirectional(bottom: 7, child: _Caret(width: 18, height: 3, blink: false))
                : Center(child: _Caret(width: 2.5, height: 26, blink: !widget.still)),
        ],
      ),
    );
    return AnimatedOpacity(
      duration: duration,
      opacity: widget.enabled ? 1 : 0.6,
      // The current box lifts off the row and glows.
      child: AnimatedSlide(
        duration: duration,
        curve: Curves.easeOutBack,
        offset: widget.active ? const Offset(0, -0.08) : Offset.zero,
        child: AnimatedScale(
          duration: duration,
          curve: Curves.easeOutBack,
          scale: widget.active ? 1.08 : 1,
          child: AnimatedBuilder(
            animation: _glow,
            builder: (_, child) => DecoratedBox(
              key: Key('code-glow-${widget.index}'),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                boxShadow: widget.active
                    ? [
                        BoxShadow(
                          color: AppColors.brightBlue.withValues(alpha: 0.30 + 0.25 * _glow.value),
                          blurRadius: 10 + 10 * _glow.value,
                          spreadRadius: 2 * _glow.value,
                          offset: const Offset(0, 5),
                        ),
                      ]
                    : const [],
              ),
              child: child,
            ),
            child: box,
          ),
        ),
      ),
    );
  }
}

/// The blinking line of the current box; steady with reduced motion.
class _Caret extends StatefulWidget {
  const _Caret({required this.width, required this.height, required this.blink});

  final double width;
  final double height;
  final bool blink;

  @override
  State<_Caret> createState() => _CaretState();
}

class _CaretState extends State<_Caret> with SingleTickerProviderStateMixin {
  late final AnimationController _blink =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1000), value: 0);

  @override
  void initState() {
    super.initState();
    if (widget.blink) _blink.repeat();
  }

  @override
  void didUpdateWidget(covariant _Caret old) {
    super.didUpdateWidget(old);
    if (widget.blink && !_blink.isAnimating) _blink.repeat();
    if (!widget.blink) {
      _blink
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _blink,
        // On for a little more than half of each second, with soft edges.
        builder: (_, child) => Opacity(
          opacity: _blink.value < 0.5
              ? 1
              : _blink.value < 0.6
                  ? 1 - (_blink.value - 0.5) * 10
                  : _blink.value < 0.9
                      ? 0
                      : (_blink.value - 0.9) * 10,
          child: child,
        ),
        child: Container(
          key: const Key('code-caret'),
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(2)),
        ),
      );
}
