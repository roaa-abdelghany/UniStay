import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../shell/app_root.dart';
import '../shell/routes.dart';
import '../state/chat_outbox_cubit.dart';
import '../state/user_list_cubit.dart';
import '../widgets/blocking.dart';
import '../widgets/chat_bubble.dart';

class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key});

  @override
  State<MessagesScreen> createState() => _MessagesScreenState();

  /// The record's count of unread messages, lowered at once for those this device has marked read
  /// since: the record follows a few seconds later. [live] can only tell when it holds every unread
  /// message.
  static int _unreadCount(
      Conversation c, String myId, LiveList<ChatMessage> live) {
    final recorded = c.unreadFor(myId);
    if (live.loading ||
        live.error != null ||
        live.items.length >= PageSizes.unread) {
      return recorded;
    }
    return min(
        recorded,
        live.items
            .where((m) => m.threadId == c.id && m.receiverId == myId)
            .length);
  }
}

class _MessagesScreenState extends State<MessagesScreen> {
  final _search = TextEditingController();
  bool _onlyUnread = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(Conversation c, String myId) {
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) return true;
    return c.nameOf(c.peerId(myId)).toLowerCase().contains(query) ||
        c.propertyTitle.toLowerCase().contains(query) ||
        c.lastText.toLowerCase().contains(query);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final me = context.watch<SessionCubit>().state.profile;
    final live = context.watch<ConversationsCubit>().state;
    final unread = context.watch<UnreadMessagesCubit>().state;
    final blocked = context.watch<BlockedCubit>().ids;
    final all = me == null
        ? <Conversation>[]
        : [
            for (final c in live.items)
              if (!blocked.contains(c.peerId(me.id))) c,
          ];
    final unreadTotal = me == null
        ? 0
        : all
            .where((c) => MessagesScreen._unreadCount(c, me.id, unread) > 0)
            .length;
    final threads = me == null
        ? <Conversation>[]
        : [
            for (final c in all)
              if (_matches(c, me.id) &&
                  (!_onlyUnread ||
                      MessagesScreen._unreadCount(c, me.id, unread) > 0))
                c,
          ];
    final footer = [
      // The latest read failed: what is listed may be out of date.
      if (live.error != null && live.items.isNotEmpty)
        LoadFailedRow(
            message: l.messagesLoadFailed,
            onRetry: context.read<ConversationsCubit>().retry),
      if (live.hasMore)
        LoadMoreButton(onPressed: context.read<ConversationsCubit>().loadMore),
      if (blocked.isNotEmpty) const BlockedPeopleRow(),
    ];
    final ar = l.localeName.startsWith('ar');
    final subtitle = all.isEmpty
        ? null
        : (unreadTotal > 0
            ? (ar
                ? '$unreadTotal محادثة غير مقروءة'
                : '$unreadTotal unread conversation${unreadTotal == 1 ? '' : 's'}')
            : (ar ? 'كل رسائلك مقروءة' : 'You are all caught up'));

    final Widget body;
    if (live.loading && live.items.isEmpty) {
      body = LoadingState(label: l.commonLoadingDots);
    } else if (live.error != null && live.items.isEmpty) {
      body = PageState(
        child: ErrorState(
          title: l.messagesLoadFailed,
          retryLabel: l.commonRetry,
          onRetry: context.read<ConversationsCubit>().retry,
        ),
      );
    } else if (all.isEmpty && footer.isEmpty) {
      body = PageState(
        child: EmptyState(
          boxed: false,
          icon: Icons.forum_outlined,
          title: l.messagesEmptyTitle,
          subtitle: l.messagesEmptySubtitle,
        ),
      );
    } else if (threads.isEmpty && footer.isEmpty) {
      body = PageState(
        child: EmptyState(
          boxed: false,
          icon: Icons.search_off_rounded,
          title: ar ? 'لا توجد نتائج' : 'No conversations found',
          subtitle:
              ar ? 'جرّب اسمًا أو كلمة أخرى.' : 'Try another name or word.',
        ),
      );
    } else {
      body = ListView.builder(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
        itemCount: threads.length + footer.length,
        itemBuilder: (context, i) {
          if (i >= threads.length) return footer[i - threads.length];
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _ConversationRow(
              conversation: threads[i],
              myId: me!.id,
              unread: MessagesScreen._unreadCount(threads[i], me.id, unread),
            ),
          );
        },
      );
    }

    return Scaffold(
      backgroundColor: p.background,
      body: Column(
        children: [
          BrandHeader(
            title: l.messagesTitle,
            subtitle: subtitle,
            trailing: all.isEmpty
                ? null
                : HeaderPill(
                    icon: _onlyUnread
                        ? Icons.mark_chat_unread_rounded
                        : Icons.mark_chat_unread_outlined,
                    label: ar ? 'غير المقروء' : 'Unread',
                    onPressed: () => setState(() => _onlyUnread = !_onlyUnread),
                  ),
            bottom: all.isEmpty
                ? null
                : SearchBox(
                    controller: _search,
                    hint: ar ? 'ابحث في المحادثات' : 'Search conversations',
                    clearTooltip: ar ? 'مسح' : 'Clear',
                    showClear: _search.text.isNotEmpty,
                    onChanged: (_) => setState(() {}),
                    onClear: () => setState(_search.clear),
                  ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

/// A conversation in the list: the other person, the listing and the newest message. Unread ones
/// are bold.
class _ConversationRow extends StatelessWidget {
  const _ConversationRow(
      {required this.conversation, required this.myId, required this.unread});

  final Conversation conversation;
  final String myId;
  final int unread;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final c = conversation;
    final isUnread = unread > 0;
    final peerId = c.peerId(myId);
    final peerName = c.nameOf(peerId);
    final name = personNameText(l, peerName);
    // One line, however the message is broken.
    final text = c.lastText.replaceAll(RegExp(r'\s+'), ' ');
    final mine = c.lastSenderId == myId;
    final previewStyle = TextStyle(
        fontSize: 14,
        fontWeight: isUnread ? FontWeight.w700 : FontWeight.w400,
        color: isUnread ? p.textPrimary : p.textSecondary);
    return Material(
      color: isUnread
          ? Color.alphaBlend(
              AppColors.primary.withValues(alpha: 0.06), p.surface)
          : p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: isUnread ? AppColors.blue200 : p.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push(
          SharedRoutes.chat,
          extra: ChatArgs(
            threadId: c.id,
            propertyId: c.propertyId,
            propertyTitle: c.propertyTitle,
            peerId: peerId,
            peerName: peerName,
            listingRemoved: c.listingRemoved,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              InitialsAvatar(
                  name: name,
                  size: 52,
                  border: isUnread ? AppColors.primary : null),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    EndedRow(
                      maxEnd: 0.4,
                      gap: 8,
                      start: UserText(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight:
                                isUnread ? FontWeight.w800 : FontWeight.w600,
                            color: p.textPrimary),
                      ),
                      end: Text(messageTimeText(l, c.updatedAt),
                          textAlign: TextAlign.end,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight:
                                  isUnread ? FontWeight.w700 : FontWeight.w400,
                              color: isUnread ? p.primaryText : p.textMuted)),
                    ),
                    UserText(
                      c.listingRemoved
                          ? l.chatListingRemovedLabel(
                              context.inSentence(c.propertyTitle))
                          : c.propertyTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color:
                              c.listingRemoved ? p.textMuted : p.primaryText),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          // The reader's own preview is a translated sentence around the message.
                          child: mine
                              ? Text(l.chatYouPreview(context.inSentence(text)),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: previewStyle)
                              : UserText(text,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: previewStyle),
                        ),
                        if (isUnread) ...[
                          const SizedBox(width: 8),
                          CountBadge(count: unread, size: 20),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One conversation about a property.
class ChatScreen extends StatefulWidget {
  const ChatScreen(
      {super.key, required this.args, this.onViewProperty, this.onViewStudent});

  final ChatArgs args;

  /// Opens the property (student app). `null` hides the "View" action.
  final void Function(BuildContext context, String propertyId)? onViewProperty;

  /// Opens the other person's student profile from the header (landlord app). `null` leaves the
  /// header's name as plain text.
  final void Function(BuildContext context, String studentId)? onViewStudent;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  /// A longer pause than this starts a new group, even from the same sender.
  static const _groupGap = Duration(minutes: 5);

  final _input = TextEditingController();
  final _scroll = ScrollController();
  StreamSubscription<List<ChatMessage>>? _sub;

  /// The query that [_sub] replaces, kept until [_sub] delivers.
  StreamSubscription<List<ChatMessage>>? _replaced;
  List<ChatMessage> _messages = const [];

  /// How many messages are asked for, and how many were asked for by the query [_messages] came
  /// from. They differ while older messages are on their way.
  int _limit = PageSizes.thread;
  int _shownLimit = PageSizes.thread;

  /// The conversation has been longer than a page, so the top row stays (see [_olderRow]).
  bool _paged = false;
  String? _lastId;
  bool _loadFailed = false;

  /// Whether the conversation's first answer has arrived.
  bool _answered = false;

  /// The ids of the messages that have been on screen since then; null before.
  Set<String>? _shown;

  /// Messages that have appeared since and have not been brought in yet (see [ArrivingMessage]).
  final _arriving = <String>{};

  @override
  void initState() {
    super.initState();
    _listen();
    _scheduleMarkRead();
  }

  /// The conversation's newest [_limit] messages, oldest first.
  void _listen() {
    final me = context.read<SessionCubit>().state.profile;
    if (me == null) return;
    // The old query is cancelled only when the new one delivers: until then its messages stay
    // cached, so the new query's first answer cannot be shorter than what is on screen.
    _replaced?.cancel();
    final replaced = _replaced = _sub;
    final limit = _limit;
    _sub = context.services.chat
        .watchThread(me.id, widget.args.threadId, limit: limit)
        .listen(
      (messages) {
        if (!mounted) return;
        replaced?.cancel();
        setState(() {
          _messages = messages;
          _shownLimit = limit;
          _paged = _paged || messages.length >= limit;
          _loadFailed = false;
          _answered = true;
        });
        context.read<ChatOutboxCubit>().delivered({
          for (final m in messages)
            if (!m.pending) m.id,
        });
        // Only a new latest message scrolls down; loading older ones stays in place.
        final lastId = messages.isEmpty ? null : messages.last.id;
        if (lastId == _lastId) return;
        _lastId = lastId;
        if (messages.any((m) => m.receiverId == me.id && !m.read)) {
          _scheduleMarkRead();
        }
        _scrollToEnd();
      },
      onError: (Object _) {
        // The stream has stopped: say so, with a retry, rather than showing an empty conversation.
        replaced?.cancel();
        if (mounted) setState(() => _loadFailed = true);
      },
    );
  }

  void _retry() {
    setState(() => _loadFailed = false);
    _listen();
  }

  void _loadOlder() {
    setState(() => _limit += PageSizes.thread);
    _listen();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _replaced?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Marks the thread read after the frame, never synchronously from build.
  void _scheduleMarkRead() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final me = context.read<SessionCubit>().state.profile;
      if (me == null ||
          context.read<BlockedCubit>().ids.contains(widget.args.peerId)) {
        return;
      }
      context.services.chat
          .markThreadRead(widget.args.threadId, me.id)
          .catchError((_) {});
    });
  }

  void _send() {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    _input.clear();
    final a = widget.args;
    // The outbox holds the text from here on, and it shows in the conversation until it is sent.
    context.read<ChatOutboxCubit>().send(
          context.me,
          threadId: a.threadId,
          propertyId: a.propertyId,
          propertyTitle: a.propertyTitle,
          receiverId: a.peerId,
          receiverName: a.peerName,
          text: text,
        );
    _scrollToEnd();
  }

  void _retrySend(String id) {
    context.read<ChatOutboxCubit>().retry(context.me, id);
    _scrollToEnd();
  }

  Widget _loadError(BuildContext context) {
    final p = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.l10n.chatLoadFailed,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: p.textSecondary),
            ),
            const SizedBox(height: 12),
            OutlineBrandButton(
                label: context.l10n.commonRetry, onPressed: _retry),
          ],
        ),
      ),
    );
  }

  /// The choices of a sheet, on a surface of their own so their ink shows; they scroll when the
  /// screen is too short for them.
  static Widget _sheetList(List<Widget> tiles) => Material(
        type: MaterialType.transparency,
        child: ListView(shrinkWrap: true, children: tiles),
      );

  Future<void> _copy(ChatMessage m) async {
    final copied = context.l10n.chatCopied;
    await Clipboard.setData(ClipboardData(text: m.text));
    if (mounted) showToast(context, copied);
  }

  /// What can be done with a message someone else sent.
  Future<void> _messageOptions(ChatMessage m) async {
    final report = await showModalCard<bool>(
      context,
      title: context.l10n.chatMessageOptions,
      builder: (sheet) => _sheetList([
        ListTile(
          leading: const Icon(Icons.copy_rounded),
          title: Text(sheet.l10n.chatCopy),
          onTap: () => Navigator.of(sheet).pop(false),
        ),
        ListTile(
          leading: const Icon(Icons.flag_outlined),
          title: Text(sheet.l10n.chatReportMessage),
          onTap: () => Navigator.of(sheet).pop(true),
        ),
      ]),
    );
    if (report == null || !mounted) return;
    await (report ? _reportMessage(m) : _copy(m));
  }

  /// Asks why a received message is reported, then files the report.
  Future<void> _reportMessage(ChatMessage m) async {
    final l = context.l10n;
    final reason = await showModalCard<String>(
      context,
      title: l.chatReportMessage,
      builder: (sheet) => _sheetList([
        for (final r in Catalog.messageReportReasons)
          ListTile(
            title: Text(reportReasonLabel(sheet.l10n, r)),
            onTap: () => Navigator.of(sheet).pop(r),
          ),
      ]),
    );
    if (reason == null || !mounted) return;
    try {
      await context.services.actions.reportMessage(context.me, m, reason);
      if (mounted) showToast(context, l.messageReportSubmitted);
    } on AppFailure catch (e) {
      if (mounted) showToast(context, failureText(l, e), ToastType.error);
    } catch (_) {
      if (mounted) showToast(context, l.reportSubmitFailed, ToastType.error);
    }
  }

  /// Shows the newest message.
  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // The list is reversed: its start, offset 0, is the bottom.
      if (!mounted || !_scroll.hasClients || _scroll.offset == 0) return;
      if (reduceMotionOf(context)) {
        _scroll.jumpTo(0);
      } else {
        _scroll.animateTo(0,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  /// [messages] and what the outbox holds for this conversation, oldest first. A message in both
  /// shows once: as the query has it, unless the attempt failed while the query still calls it
  /// unconfirmed.
  List<OutgoingMessage> _lines(
      List<ChatMessage> messages, Iterable<OutgoingMessage> outbox) {
    final waiting = {for (final o in outbox) o.message.id: o};
    final lines = <OutgoingMessage>[];
    for (final m in messages) {
      final o = waiting.remove(m.id);
      lines.add(o != null && o.failed && m.pending ? o : OutgoingMessage(m));
    }
    for (final o in waiting.values) {
      // After the last message that is not newer.
      var at = lines.length;
      while (at > 0 && lines[at - 1].message.createdAt > o.message.createdAt) {
        at--;
      }
      lines.insert(at, o);
    }
    return lines;
  }

  /// Marks which of [lines] are new on screen: those below what was already there. What the
  /// conversation opens with, and older messages loaded on request, are not.
  void _noteArrivals(List<OutgoingMessage> lines) {
    if (!_answered) return;
    final shown = _shown;
    if (shown == null) {
      _shown = {for (final line in lines) line.message.id};
      return;
    }
    final first = lines.indexWhere((line) => shown.contains(line.message.id));
    // Over an empty screen only a single message is a new one: several are the conversation
    // arriving.
    final below = first >= 0
        ? lines.skip(first + 1)
        : (lines.length == 1 ? lines : const <OutgoingMessage>[]);
    for (final line in below) {
      if (!shown.contains(line.message.id)) _arriving.add(line.message.id);
    }
    shown.addAll([for (final line in lines) line.message.id]);
  }

  static DateTime _dayOf(ChatMessage m) =>
      DateUtils.dateOnly(DateTime.fromMillisecondsSinceEpoch(m.createdAt));

  /// Whether [newer] continues the run of messages that [older] belongs to.
  static bool _grouped(ChatMessage older, ChatMessage newer) =>
      older.senderId == newer.senderId &&
      _dayOf(older) == _dayOf(newer) &&
      newer.createdAt - older.createdAt <= _groupGap.inMilliseconds;

  /// The message at [i], with the day above it when it is the first one shown for that day. Only
  /// what is above a message depends on the older ones, so loading those moves nothing below.
  Widget _line(List<OutgoingMessage> lines, int i, String? myId,
      {required bool canSend}) {
    final line = lines[i];
    final m = line.message;
    final older = i > 0 ? lines[i - 1].message : null;
    final newer = i + 1 < lines.length ? lines[i + 1].message : null;
    final mine = m.senderId == myId;
    final newDay = older == null || _dayOf(older) != _dayOf(m);
    return Column(
      // So that a message keeps its place in the tree when newer ones push it up the list.
      key: ValueKey(m.id),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (newDay) _DaySeparator(label: dayText(context.l10n, m.createdAt)),
        Padding(
          padding:
              EdgeInsets.only(top: newDay ? 0 : (_grouped(older, m) ? 2 : 12)),
          child: ArrivingMessage(
            // True once: scrolled away and back, it is simply there.
            arrives: _arriving.remove(m.id),
            child: ChatBubble(
              message: m,
              mine: mine,
              endsGroup: newer == null || !_grouped(m, newer),
              failure: line.failure,
              // A long press copies one's own message; for a received one it also offers a report.
              onLongPress: () => mine ? _copy(m) : _messageOptions(m),
              onRetry: line.failed && canSend ? () => _retrySend(m.id) : null,
              onDiscard: line.failed
                  ? () => context.read<ChatOutboxCubit>().discard(m.id)
                  : null,
            ),
          ),
        ),
      ],
    );
  }

  /// "Load older messages" above the oldest message. It keeps its height when there is nothing
  /// more to load: taking the row away would move the messages under a reader at the top.
  Widget _olderRow() {
    final loading = _limit != _shownLimit;
    return Stack(
      alignment: Alignment.center,
      children: [
        Visibility(
          visible: !loading && _messages.length >= _shownLimit,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: LoadMoreButton(
              label: context.l10n.chatLoadOlder, onPressed: _loadOlder),
        ),
        if (loading)
          const SizedBox.square(
              dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final me = context.watch<SessionCubit>().state.profile;
    final blocked = context
        .watch<BlockedCubit>()
        .state
        .items
        .where((b) => b.id == widget.args.peerId)
        .firstOrNull;
    // A blocked person's messages are hidden.
    final msgs = blocked == null
        ? _messages
        : _messages.where((m) => m.senderId == me?.id).toList();
    final lines = _lines(
      msgs,
      context.watch<ChatOutboxCubit>().state.where((o) =>
          o.message.threadId == widget.args.threadId &&
          o.message.senderId == me?.id),
    );
    _noteArrivals(lines);
    // Where each message is in the reversed list.
    final places = {
      for (var i = 0; i < lines.length; i++)
        lines[i].message.id: lines.length - 1 - i
    };
    final canSend = blocked == null &&
        widget.args.peerName.trim().isNotEmpty &&
        !widget.args.listingRemoved;
    final top = _paged ? 1 : 0;
    // A deleted account has no name, and no profile either.
    final viewStudent =
        widget.args.peerId.isEmpty || widget.args.peerName.trim().isEmpty
            ? null
            : widget.onViewStudent;

    return Scaffold(
      backgroundColor: p.background,
      appBar: SubHeader(
        title: context
            .inSentence(personNameText(context.l10n, widget.args.peerName)),
        onTitleTap: viewStudent == null
            ? null
            : () => viewStudent(context, widget.args.peerId),
        titleTooltip: context.l10n.studentProfileOpen,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.onViewProperty != null && !widget.args.listingRemoved)
              Flexible(
                child: TextButton(
                  onPressed: () =>
                      widget.onViewProperty!(context, widget.args.propertyId),
                  style: TextButton.styleFrom(
                      foregroundColor: p.textSecondary,
                      padding: const EdgeInsets.symmetric(horizontal: 8)),
                  child: Text(context.l10n.chatViewProperty,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600)),
                ),
              ),
            if (blocked == null && widget.args.peerId.isNotEmpty) ...[
              CircleIconBtn(
                icon: Icons.block_rounded,
                tooltip: context.l10n.blockAction,
                iconSize: 18,
                foreground: p.textSecondary,
                onPressed: () => confirmBlock(context,
                    userId: widget.args.peerId, name: widget.args.peerName),
              ),
            ],
          ],
        ),
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: p.surface,
            padding: const EdgeInsetsDirectional.fromSTEB(60, 0, 16, 8),
            child: UserText(
              widget.args.propertyTitle,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: p.primaryText),
            ),
          ),
          Expanded(
            child: _loadFailed
                ? _loadError(context)
                : lines.isEmpty && top == 0
                    ? Center(
                        child: Text(
                          context.l10n.chatStartPrompt(
                              context.inSentence(widget.args.propertyTitle)),
                          textAlign: TextAlign.center,
                          style:
                              TextStyle(fontSize: 14, color: p.textSecondary),
                        ),
                      )
                    // Reversed: item 0 is the newest message, at the bottom, and older ones are
                    // added at the far end without moving what is on screen.
                    : ListView.builder(
                        controller: _scroll,
                        reverse: true,
                        padding: const EdgeInsets.all(16),
                        itemCount: lines.length + top,
                        findChildIndexCallback: (key) =>
                            key is ValueKey<String> ? places[key.value] : null,
                        itemBuilder: (context, i) => i < lines.length
                            ? _line(lines, lines.length - 1 - i, me?.id,
                                canSend: canSend)
                            : _olderRow(),
                      ),
          ),
          Container(
            decoration: BoxDecoration(
                color: p.surface,
                border: Border(top: BorderSide(color: p.border))),
            padding: const EdgeInsets.all(12),
            child: SafeArea(
              top: false,
              child: widget.args.peerName.trim().isEmpty
                  ? Text(context.l10n.chatPeerDeleted,
                      style: TextStyle(fontSize: 14, color: p.textSecondary))
                  : blocked == null && widget.args.listingRemoved
                      ? Text(context.l10n.chatListingRemovedNote,
                          style:
                              TextStyle(fontSize: 14, color: p.textSecondary))
                      : blocked != null
                          ? Row(
                              children: [
                                Expanded(
                                  child: Text(
                                      context.l10n.blockedBanner(
                                          context.inSentence(personNameText(
                                              context.l10n, blocked.name))),
                                      style: TextStyle(
                                          fontSize: 14,
                                          color: p.textSecondary)),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      unblockUser(context, blocked),
                                  child: Text(context.l10n.unblockAction),
                                ),
                              ],
                            )
                          : Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _input,
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          ChatMessage.maxTextLength)
                                    ],
                                    // Grows with the text, up to five lines. Enter starts a new line.
                                    minLines: 1,
                                    maxLines: 5,
                                    keyboardType: TextInputType.multiline,
                                    textInputAction: TextInputAction.newline,
                                    textCapitalization:
                                        TextCapitalization.sentences,
                                    style: TextStyle(
                                        fontSize: 15, color: p.textPrimary),
                                    decoration: InputDecoration(
                                      hintText: context.l10n.chatInputHint,
                                      fillColor: p.chip,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                              horizontal: 16, vertical: 14),
                                      border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(22),
                                          borderSide: BorderSide.none),
                                      enabledBorder: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(22),
                                          borderSide: BorderSide.none),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(22),
                                        borderSide: const BorderSide(
                                            color: AppColors.primary, width: 2),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                CircleIconBtn(
                                  icon: Icons.send_rounded,
                                  tooltip: context.l10n.commonSend,
                                  iconSize: 18,
                                  background: AppColors.primary,
                                  foreground: Colors.white,
                                  onPressed: _send,
                                ),
                              ],
                            ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DaySeparator extends StatelessWidget {
  const _DaySeparator({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Semantics(
          header: true,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
                color: p.chip, borderRadius: BorderRadius.circular(999)),
            child: Text(label,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: p.textSecondary)),
          ),
        ),
      ),
    );
  }
}
