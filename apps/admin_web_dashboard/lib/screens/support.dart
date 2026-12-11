import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

/// The support inbox: everyone's tickets, and the conversation of one.
class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key, required this.services, required this.adminId});

  final UniStayServices services;
  final String adminId;

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  /// The state shown; null for all.
  SupportStatus? _filter = SupportStatus.open;
  late Stream<List<SupportTicket>>? _all = widget.services.support?.watchAll();

  void _retry() => setState(() {
        _all = widget.services.support?.watchAll();
      });

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final support = widget.services.support;
    return StreamBuilder<List<SupportTicket>>(
      stream: _all,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
              child: ErrorState(title: l.supportLoadFailed, retryLabel: l.commonTryAgain, onRetry: _retry));
        }
        final tickets = snapshot.data;
        if (support != null && tickets == null) return LoadingState(label: l.commonLoadingDots);
        final shown = [
          for (final t in tickets ?? const <SupportTicket>[])
            if (_filter == null || t.status == _filter) t,
        ];
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (value, label) in [
                  (SupportStatus.open, l.supportStatusOpen),
                  (SupportStatus.answered, l.supportStatusAnswered),
                  (SupportStatus.closed, l.supportStatusClosed),
                  (null, l.supportAll),
                ])
                  ChoiceChip(
                    label: Text(
                        '$label (${(tickets ?? const []).where((t) => value == null || t.status == value).length})'),
                    selected: _filter == value,
                    onSelected: (_) => setState(() => _filter = value),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (shown.isEmpty) Text(l.supportInboxEmpty, style: TextStyle(color: p.textSecondary)),
            for (final t in shown)
              SupportTicketTile(
                ticket: t,
                who: '${t.userName} (${t.role})',
                unread: t.status == SupportStatus.open,
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => _Thread(support: support!, ticketId: t.id, adminId: widget.adminId))),
              ),
          ],
        );
      },
    );
  }
}

class _Thread extends StatefulWidget {
  const _Thread({required this.support, required this.ticketId, required this.adminId});

  final SupportRepository support;
  final String ticketId;
  final String adminId;

  @override
  State<_Thread> createState() => _ThreadState();
}

class _ThreadState extends State<_Thread> {
  late final _ticket = widget.support.watch(widget.ticketId);
  late final _messages = widget.support.watchMessages(widget.ticketId);

  Future<bool> _try(Future<void> Function() write) async {
    try {
      await write();
      return true;
    } catch (_) {
      if (mounted) showToast(context, context.l10n.supportSendFailed, ToastType.error);
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return StreamBuilder<SupportTicket?>(
      stream: _ticket,
      builder: (context, ticketSnapshot) {
        final ticket = ticketSnapshot.data;
        final closed = ticket?.status == SupportStatus.closed;
        return Scaffold(
          appBar: AppBar(
            title: Text(ticket == null ? l.adminNavSupport : '${ticket.subject} · ${ticket.userName}'),
            actions: [
              if (ticket != null)
                TextButton.icon(
                  onPressed: () => _try(() => widget.support.setClosed(ticket.id, !closed)),
                  icon: Icon(closed ? Icons.restore_rounded : Icons.task_alt_rounded),
                  label: Text(closed ? l.supportReopen : l.supportClose),
                ),
              const SizedBox(width: 8),
            ],
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: StreamBuilder<List<SupportMessage>>(
                stream: _messages,
                builder: (context, snapshot) {
                  if (snapshot.hasError) return ErrorState(title: l.supportLoadFailed);
                  final messages = snapshot.data;
                  if (messages == null) return LoadingState(label: l.commonLoadingDots);
                  return UniThread(
                    messages: [
                      for (final m in messages)
                        UniThreadMessage(
                            id: m.id,
                            text: m.text,
                            mine: m.fromSupport,
                            author: ticket?.userName,
                            at: m.createdAt),
                    ],
                    onSend: (text) => _try(() => widget.support
                        .send(widget.ticketId, senderId: widget.adminId, text: text, fromSupport: true)),
                    hint: l.supportReplyHint,
                    sendTooltip: l.supportSubmit,
                    note: closed ? l.supportClosedNote : null,
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}
