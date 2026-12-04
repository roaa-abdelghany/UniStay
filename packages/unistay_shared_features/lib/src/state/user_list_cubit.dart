import 'dart:async';

import 'package:flutter/foundation.dart' show protected;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

class LiveList<T> {
  const LiveList({this.items = const [], this.loading = true, this.error, this.hasMore = false});
  final List<T> items;
  final bool loading;
  final String? error;

  /// The list is read a page at a time and the last page was full.
  final bool hasMore;

  /// Every entry there is has been read, so a count over [items] is exact.
  bool get isComplete => !loading && error == null && !hasMore;
}

/// What to show for [count], counted over the entries of [list]: the number alone only when it is
/// exact, "N+" while there may be more, "…" before anything arrived and "–" when the list could not be
/// read. [also] is another list that, once complete, holds every entry counted.
String liveCount(int count, LiveList<Object?> list, {LiveList<Object?>? also}) {
  if (list.isComplete || (also?.isComplete ?? false)) return '$count';
  if (list.error != null) return '–';
  if (list.loading && list.items.isEmpty) return '…';
  return '$count+';
}

/// A live Firestore list that follows the signed-in user: it (re)subscribes
/// whenever the user id changes and clears itself on sign-out.
class UserListCubit<T> extends Cubit<LiveList<T>> {
  UserListCubit({required SessionCubit session, required Stream<List<T>> Function(UserProfile me) source})
      : this.paged(session: session, pageSize: 0, source: (me, _) => source(me));

  /// A list read a page at a time: [source] delivers at most `limit` records, and [loadMore]
  /// raises that limit by [pageSize].
  UserListCubit.paged({
    required SessionCubit session,
    required Stream<List<T>> Function(UserProfile me, int limit) source,
    required this.pageSize,
  })  : _source = source,
        super(LiveList<T>()) {
    _sessionSub = session.stream.listen(_onSession);
    _onSession(session.state);
  }

  /// 0 for a list that is read whole.
  final int pageSize;
  final Stream<List<T>> Function(UserProfile me, int limit) _source;
  StreamSubscription<SessionState>? _sessionSub;
  StreamSubscription<List<T>>? _dataSub;
  UserProfile? _me;
  int _limit = 0;

  /// What the source delivered last, before [visible].
  List<T> _received = const [];

  /// The entries to show out of those the source delivered. A subclass that overrides it calls
  /// [refresh] when its answer changes.
  @protected
  List<T> visible(List<T> items) => items;

  /// Called when another account, or nobody, takes over, before that account's list is read.
  @protected
  void onAccountChanged() {}

  /// Shows [visible] again over the entries already read.
  @protected
  void refresh() {
    if (isClosed) return;
    emit(LiveList<T>(items: visible(_received), loading: state.loading, error: state.error, hasMore: state.hasMore));
  }

  void _onSession(SessionState s) {
    final uid = s.profile?.id;
    if (uid == _me?.id) return;
    _me = s.profile;
    _limit = pageSize;
    _dataSub?.cancel();
    _received = <T>[];
    onAccountChanged();
    if (uid == null) {
      emit(LiveList<T>(loading: false));
      return;
    }
    emit(LiveList<T>());
    _listen();
  }

  void _listen() {
    _dataSub?.cancel();
    final limit = _limit;
    _dataSub = _source(_me!, limit).listen(
      (items) {
        _received = items;
        emit(LiveList<T>(items: visible(items), loading: false, hasMore: pageSize > 0 && items.length >= limit));
      },
      onError: (Object e) => emit(LiveList<T>(items: state.items, loading: false, error: '$e')),
    );
  }

  /// Reads the list again after it could not be read. What had arrived stays on screen meanwhile.
  void retry() {
    if (_me == null || state.error == null) return;
    emit(LiveList<T>(items: state.items, hasMore: state.hasMore));
    _listen();
  }

  /// Reads one more page. Does nothing unless the list says there may be more.
  void loadMore() {
    if (_me == null || !state.hasMore) return;
    _limit += pageSize;
    emit(LiveList<T>(items: state.items));
    _listen();
  }

  @override
  Future<void> close() {
    _sessionSub?.cancel();
    _dataSub?.cancel();
    return super.close();
  }
}

/// Typed subclasses so screens can `context.watch<ConversationsCubit>()`.
///
/// The conversation list, newest first. An open conversation reads its own messages.
class ConversationsCubit extends UserListCubit<Conversation> {
  ConversationsCubit({required super.session, required ChatRepository chat})
      : super.paged(
          source: (me, limit) => chat.watchConversations(me.id, limit: limit),
          pageSize: PageSizes.conversations,
        );
}

/// Unread messages to the user, up to [PageSizes.unread].
class UnreadMessagesCubit extends UserListCubit<ChatMessage> {
  UnreadMessagesCubit({required super.session, required ChatRepository chat})
      : super(source: (me) => chat.watchUnread(me.id, limit: PageSizes.unread));
}

/// The people the user blocked.
class BlockedCubit extends UserListCubit<BlockedUser> {
  BlockedCubit({required super.session, required ChatRepository chat})
      : super(source: (me) => chat.watchBlocked(me.id));

  Set<String> get ids => {for (final b in state.items) b.id};
}

/// A deletion of inbox entries that the user can still take back, until [NotificationsCubit.undoWindow]
/// has passed.
class NotificationRemoval {
  NotificationRemoval._(this._covers, this._send);

  final bool Function(AppNotification n) _covers;
  final Future<void> Function() _send;
  final _closed = Completer<void>();
  final _sent = Completer<bool>();
  Timer? _timer;

  /// Completes when it can no longer be taken back: it is being sent, was undone, or was dropped.
  Future<void> get closed => _closed.future;

  /// Completes once the deletion was sent: false when it failed and the entries are back. It never
  /// completes for a removal that was undone or dropped.
  Future<bool> get sent => _sent.future;

  void _close() {
    _timer?.cancel();
    if (!_closed.isCompleted) _closed.complete();
  }
}

/// The inbox. A deletion is held back for [undoWindow]: its entries leave the list (and so the badge)
/// at once and the delete is sent when the window ends. The cubit lives as long as the app, so leaving
/// the screen changes nothing. A removal belongs to the account that asked for it: when that account
/// signs out or another takes over, what was not sent yet is dropped.
class NotificationsCubit extends UserListCubit<AppNotification> {
  NotificationsCubit({required super.session, required NotificationRepository notifications})
      : _notifications = notifications,
        super.paged(
          source: (me, limit) => notifications.watch(me.id, limit: limit),
          pageSize: PageSizes.notifications,
        );

  static const undoWindow = Duration(seconds: 5);

  final NotificationRepository _notifications;

  /// The removals waiting for their window to end, and those being sent.
  final _removals = <NotificationRemoval>{};

  int get unread => state.items.where((n) => !n.read).length;

  /// Removes one entry of the list. Null when it is not in the list.
  NotificationRemoval? delete(String notificationId) {
    final uid = _me?.id;
    if (uid == null || !state.items.any((n) => n.id == notificationId)) return null;
    return _hold(NotificationRemoval._(
      (n) => n.id == notificationId,
      () => _notifications.delete(uid, notificationId),
    ));
  }

  /// Removes everything the user saw when asking to clear the inbox of account [uid]: the entries up
  /// to [newest], the latest creation time shown then. Later arrivals stay. Null when that account is
  /// no longer the signed-in one.
  NotificationRemoval? clearAll({required String uid, required int newest}) {
    if (uid != _me?.id) return null;
    final before = newest + 1;
    return _hold(NotificationRemoval._(
      (n) => n.createdAt < before,
      () => _notifications.deleteAllBefore(uid, before),
    ));
  }

  /// Takes [removal] back. Does nothing once its window has ended.
  void undo(NotificationRemoval removal) {
    if (removal._closed.isCompleted) return;
    removal._close();
    _removals.remove(removal);
    refresh();
  }

  @override
  List<AppNotification> visible(List<AppNotification> items) => _removals.isEmpty
      ? items
      : [
          for (final n in items)
            if (!_removals.any((r) => r._covers(n))) n,
        ];

  @override
  void onAccountChanged() => _drop();

  @override
  Future<void> close() {
    _drop();
    return super.close();
  }

  NotificationRemoval _hold(NotificationRemoval removal) {
    _removals.add(removal);
    removal._timer = Timer(undoWindow, () => _commit(removal));
    refresh();
    return removal;
  }

  Future<void> _commit(NotificationRemoval removal) async {
    removal._close();
    var ok = true;
    try {
      await removal._send();
    } catch (_) {
      ok = false;
    }
    // Dropped while it was being sent: the screen now belongs to someone else.
    if (!_removals.remove(removal)) return;
    // The source no longer has the deleted entries; after a failure they show again.
    refresh();
    removal._sent.complete(ok);
  }

  void _drop() {
    for (final removal in _removals) {
      removal._close();
    }
    _removals.clear();
  }
}
