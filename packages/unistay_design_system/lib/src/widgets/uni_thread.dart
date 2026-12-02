import 'package:flutter/material.dart';

import '../tokens/colors.dart';

/// One message of a [UniThread].
class UniThreadMessage {
  const UniThreadMessage({required this.id, required this.text, required this.mine, this.author, this.at = 0});

  final String id;
  final String text;

  /// Written on this side: shown at the end side, in the brand colour.
  final bool mine;

  /// Who wrote it, shown above a message of the other side.
  final String? author;

  /// When it was written, in milliseconds since the epoch; 0 for unknown.
  final int at;
}

/// A conversation: its messages with the newest at the foot, and a box to write the next one.
class UniThread extends StatefulWidget {
  const UniThread({
    super.key,
    required this.messages,
    required this.onSend,
    required this.hint,
    required this.sendTooltip,
    this.empty,
    this.note,
    this.maxLength = 2000,
  });

  final List<UniThreadMessage> messages;

  /// Sends the text; false keeps it in the box to be tried again.
  final Future<bool> Function(String text) onSend;

  final String hint;
  final String sendTooltip;

  /// Shown while there is no message.
  final Widget? empty;

  /// A line above the box, such as that the matter is closed.
  final String? note;

  final int maxLength;

  @override
  State<UniThread> createState() => _UniThreadState();
}

class _UniThreadState extends State<UniThread> {
  final _text = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    final sent = await widget.onSend(text);
    if (!mounted) return;
    setState(() => _sending = false);
    if (sent) _text.clear();
  }

  String _when(BuildContext context, int at) {
    final time = DateTime.fromMillisecondsSinceEpoch(at);
    final l = MaterialLocalizations.of(context);
    final clock = l.formatTimeOfDay(TimeOfDay.fromDateTime(time));
    return DateUtils.isSameDay(time, DateTime.now()) ? clock : '${l.formatShortDate(time)} · $clock';
  }

  Widget _bubble(BuildContext context, UniThreadMessage m) {
    final p = context.palette;
    return Align(
      alignment: m.mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: m.mine ? AppColors.primary : p.surfaceMuted,
            // Stands out on a background of its own colour too.
            border: m.mine ? null : Border.all(color: p.borderStrong),
            borderRadius: BorderRadiusDirectional.only(
              topStart: const Radius.circular(16),
              topEnd: const Radius.circular(16),
              bottomStart: Radius.circular(m.mine ? 16 : 4),
              bottomEnd: Radius.circular(m.mine ? 4 : 16),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!m.mine && m.author != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(m.author!,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.primaryText)),
                ),
              Text(m.text, style: TextStyle(fontSize: 14, height: 1.45, color: m.mine ? Colors.white : p.textPrimary)),
              if (m.at > 0) ...[
                const SizedBox(height: 4),
                Text(_when(context, m.at),
                    style: TextStyle(fontSize: 11, color: m.mine ? Colors.white70 : p.textSecondary)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final messages = widget.messages;
    return Column(
      children: [
        Expanded(
          child: messages.isEmpty
              ? Center(child: SingleChildScrollView(child: widget.empty ?? const SizedBox.shrink()))
              : ListView.builder(
                  // From the foot, so that the newest is in view as it arrives.
                  reverse: true,
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  itemBuilder: (context, i) {
                    final m = messages[messages.length - 1 - i];
                    return KeyedSubtree(key: ValueKey(m.id), child: _bubble(context, m));
                  },
                ),
        ),
        Material(
          color: p.surface,
          child: SafeArea(
            top: false,
            child: Container(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border))),
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.note != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(widget.note!,
                          textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: p.textSecondary)),
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('thread-input'),
                          controller: _text,
                          minLines: 1,
                          maxLines: 5,
                          maxLength: widget.maxLength,
                          textInputAction: TextInputAction.newline,
                          decoration: InputDecoration(
                            hintText: widget.hint,
                            counterText: '',
                            filled: true,
                            fillColor: p.surfaceMuted,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        key: const Key('thread-send'),
                        tooltip: widget.sendTooltip,
                        onPressed: _sending ? null : _send,
                        style: IconButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(48, 48)),
                        icon: _sending
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.send_rounded, size: 20),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
