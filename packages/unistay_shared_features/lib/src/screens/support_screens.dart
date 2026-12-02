import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../shell/app_root.dart';

String supportCategoryLabel(AppLocalizations l, SupportCategory c) => switch (c) {
      SupportCategory.chat => l.supportCategoryChat,
      SupportCategory.account => l.supportCategoryAccount,
      SupportCategory.booking => l.supportCategoryBooking,
      SupportCategory.listing => l.supportCategoryListing,
      SupportCategory.other => l.supportCategoryOther,
    };

/// A ticket's state as a coloured pill.
class SupportStatusPill extends StatelessWidget {
  const SupportStatusPill(this.status, {super.key});

  final SupportStatus status;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final (label, background, foreground) = switch (status) {
      SupportStatus.open => (l.supportStatusOpen, p.primarySoft, p.primaryText),
      SupportStatus.answered => (l.supportStatusAnswered, AppColors.emerald700, Colors.white),
      SupportStatus.closed => (l.supportStatusClosed, p.chip, p.textSecondary),
    };
    return Pill(
        label: label,
        background: background,
        foreground: foreground,
        fontSize: 12,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3));
  }
}

void _push(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

/// The part of the help centre that reaches support: chat, a ticket or an email, and the
/// account's tickets. [onEmail] writes the email.
class SupportHub extends StatefulWidget {
  const SupportHub({super.key, required this.support, required this.onEmail});

  final SupportRepository support;
  final VoidCallback onEmail;

  @override
  State<SupportHub> createState() => _SupportHubState();
}

class _SupportHubState extends State<SupportHub> {
  late Stream<List<SupportTicket>> _mine = widget.support.watchMine(context.me.id);
  List<SupportTicket> _tickets = const [];

  void _retry() => setState(() {
        _mine = widget.support.watchMine(context.me.id);
      });

  /// The chat that is still going on, or a new one.
  void _chat() {
    final running = _tickets
        .where((t) => t.category == SupportCategory.chat && t.status != SupportStatus.closed)
        .firstOrNull;
    _push(context, SupportThreadScreen(support: widget.support, ticketId: running?.id));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return StreamBuilder<List<SupportTicket>>(
      stream: _mine,
      builder: (context, snapshot) {
        _tickets = snapshot.data ?? const [];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.primary, AppColors.navy],
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.support_agent_rounded, size: 40, color: Colors.white),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l.supportHeading,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white)),
                        const SizedBox(height: 4),
                        Text(l.supportSubheading, style: const TextStyle(fontSize: 13, color: Colors.white)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _Way(
              key: const Key('support-chat'),
              icon: Icons.forum_rounded,
              title: l.supportChat,
              detail: l.supportChatDetail,
              onTap: _chat,
            ),
            _Way(
              key: const Key('support-ticket'),
              icon: Icons.confirmation_number_rounded,
              title: l.supportNewTicket,
              detail: l.supportNewTicketDetail,
              onTap: () => _push(context, NewTicketScreen(support: widget.support)),
            ),
            _Way(
              key: const Key('support-email'),
              icon: Icons.mail_rounded,
              title: l.supportEmail,
              detail: supportEmail,
              onTap: widget.onEmail,
            ),
            const SizedBox(height: 12),
            Text(l.supportMyTickets,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: p.textPrimary)),
            const SizedBox(height: 8),
            if (snapshot.hasError)
              ErrorState(title: l.supportLoadFailed, retryLabel: l.commonRetry, onRetry: _retry)
            else if (!snapshot.hasData)
              LoadingState(label: l.commonLoadingDots)
            else if (_tickets.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(l.supportNoTickets, style: TextStyle(fontSize: 14, color: p.textSecondary)),
              )
            else
              for (final t in _tickets)
                SupportTicketTile(
                  ticket: t,
                  unread: t.unread,
                  onTap: () => _push(context, SupportThreadScreen(support: widget.support, ticketId: t.id)),
                ),
          ],
        );
      },
    );
  }
}

class _Way extends StatelessWidget {
  const _Way({super.key, required this.icon, required this.title, required this.detail, required this.onTap});

  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: p.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: p.borderStrong)),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          onTap: onTap,
          leading: CircleAvatar(
              backgroundColor: p.primarySoft, child: Icon(icon, size: 20, color: p.primaryText)),
          title: Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
          subtitle: Text(detail, style: TextStyle(fontSize: 12, color: p.textSecondary)),
          // Mirrors itself in right-to-left layouts.
          trailing: Icon(Icons.chevron_right_rounded, color: p.textSecondary),
        ),
      ),
    );
  }
}

/// A ticket in a list, here and in the administrators' inbox.
class SupportTicketTile extends StatelessWidget {
  const SupportTicketTile({super.key, required this.ticket, required this.onTap, this.unread = false, this.who});

  final SupportTicket ticket;
  final VoidCallback onTap;
  final bool unread;

  /// Whose it is, where that needs saying.
  final String? who;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: unread ? p.primarySoft : p.surfaceMuted,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (unread) ...[
                      Semantics(
                        label: l.supportUnread,
                        child: Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.rose600)),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Text(ticket.subject,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                    ),
                    const SizedBox(width: 8),
                    SupportStatusPill(ticket.status),
                  ],
                ),
                const SizedBox(height: 4),
                Text(ticket.lastMessage,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: p.textBody)),
                const SizedBox(height: 6),
                Text(
                    [if (who != null) who!, supportCategoryLabel(l, ticket.category)].join(' · '),
                    style: TextStyle(fontSize: 12, color: p.textSecondary)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A new ticket: what it is about, a subject and the first message.
class NewTicketScreen extends StatefulWidget {
  const NewTicketScreen({super.key, required this.support});

  final SupportRepository support;

  @override
  State<NewTicketScreen> createState() => _NewTicketScreenState();
}

class _NewTicketScreenState extends State<NewTicketScreen> {
  final _subject = TextEditingController();
  final _text = TextEditingController();
  SupportCategory _category = SupportCategory.account;
  bool _busy = false;

  @override
  void dispose() {
    _subject.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy) return;
    final l = context.l10n;
    final subject = _subject.text.trim(), text = _text.text.trim();
    if (subject.isEmpty || text.isEmpty) return showToast(context, l.supportFillBoth, ToastType.error);
    setState(() => _busy = true);
    try {
      final id = await widget.support.open(me: context.me, category: _category, subject: subject, text: text);
      if (!mounted) return;
      showToast(context, context.l10n.supportSent);
      Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => SupportThreadScreen(support: widget.support, ticketId: id)));
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      showToast(context, context.l10n.supportSendFailed, ToastType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    InputDecoration box(String label) => InputDecoration(
        labelText: label,
        alignLabelWithHint: true,
        filled: true,
        fillColor: p.surfaceMuted,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none));
    return Scaffold(
      backgroundColor: p.surface,
      appBar: SubHeader(title: l.supportNewTicket),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(l.supportAbout, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in SupportCategory.values.where((c) => c != SupportCategory.chat))
                ChoiceChip(
                  label: Text(supportCategoryLabel(l, c)),
                  selected: _category == c,
                  onSelected: (_) => setState(() => _category = c),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
              key: const Key('ticket-subject'),
              controller: _subject,
              maxLength: SupportTicket.maxSubject,
              textInputAction: TextInputAction.next,
              decoration: box(l.supportSubject)),
          const SizedBox(height: 8),
          TextField(
              key: const Key('ticket-message'),
              controller: _text,
              minLines: 5,
              maxLines: 10,
              maxLength: SupportTicket.maxText,
              decoration: box(l.supportMessage)),
          const SizedBox(height: 16),
          PrimaryButton(
              label: l.supportSubmit, icon: Icons.send_rounded, loading: _busy, onPressed: _send, fontSize: 14),
        ],
      ),
    );
  }
}

/// A ticket's conversation. Without [ticketId] it is a chat that starts with its first message.
class SupportThreadScreen extends StatefulWidget {
  const SupportThreadScreen({super.key, required this.support, this.ticketId});

  final SupportRepository support;
  final String? ticketId;

  @override
  State<SupportThreadScreen> createState() => _SupportThreadScreenState();
}

class _SupportThreadScreenState extends State<SupportThreadScreen> {
  String? _id;
  Stream<SupportTicket?>? _ticket;
  Stream<List<SupportMessage>>? _messages;

  @override
  void initState() {
    super.initState();
    if (widget.ticketId case final id?) _follow(id);
  }

  void _follow(String id) {
    _id = id;
    _ticket = widget.support.watch(id);
    _messages = widget.support.watchMessages(id);
  }

  Future<bool> _send(String text) async {
    final me = context.me;
    try {
      final id = _id;
      if (id == null) {
        final opened = await widget.support.open(
            me: me, category: SupportCategory.chat, subject: context.l10n.supportChatSubject, text: text);
        if (mounted) setState(() => _follow(opened));
      } else {
        await widget.support.send(id, senderId: me.id, text: text, fromSupport: false);
      }
      return true;
    } catch (_) {
      if (mounted) showToast(context, context.l10n.supportSendFailed, ToastType.error);
      return false;
    }
  }

  Future<void> _close(String id) async {
    try {
      await widget.support.setClosed(id, true);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.supportSendFailed, ToastType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return StreamBuilder<SupportTicket?>(
      stream: _ticket,
      builder: (context, ticketSnapshot) {
        final ticket = ticketSnapshot.data;
        // An answer on the screen is a read one.
        if (ticket != null && ticket.unread) {
          WidgetsBinding.instance
              .addPostFrameCallback((_) => widget.support.markRead(ticket.id).catchError((Object _) {}));
        }
        final closed = ticket?.status == SupportStatus.closed;
        return Scaffold(
          backgroundColor: p.surface,
          appBar: SubHeader(
            title: ticket?.subject ?? l.supportChat,
            trailing: ticket == null || closed
                ? null
                : IconButton(
                    key: const Key('ticket-close'),
                    tooltip: l.supportClose,
                    icon: const Icon(Icons.task_alt_rounded),
                    onPressed: () => _close(ticket.id),
                  ),
          ),
          body: StreamBuilder<List<SupportMessage>>(
            stream: _messages,
            builder: (context, snapshot) {
              if (snapshot.hasError) return Center(child: ErrorState(title: l.supportLoadFailed));
              if (_id != null && !snapshot.hasData) return LoadingState(label: l.commonLoadingDots);
              return UniThread(
                messages: [
                  for (final m in snapshot.data ?? const <SupportMessage>[])
                    UniThreadMessage(
                        id: m.id, text: m.text, mine: !m.fromSupport, author: l.supportTeam, at: m.createdAt),
                ],
                onSend: _send,
                hint: l.supportWriteHint,
                sendTooltip: l.supportSubmit,
                note: closed ? l.supportClosedNote : null,
                empty: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    children: [
                      Icon(Icons.forum_outlined, size: 48, color: p.primaryText),
                      const SizedBox(height: 12),
                      Text(l.supportChatEmpty,
                          textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: p.textBody)),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
