import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// A message on its way: being sent, or refused and kept for another try.
class OutgoingMessage {
  const OutgoingMessage(this.message, {this.failure});

  final ChatMessage message;

  /// Why the last attempt failed; null while one is under way.
  final Object? failure;

  bool get failed => failure != null;
}

/// The messages this device is sending. An entry stays until the server has accepted it or the user
/// discards it, so leaving the conversation loses no text. Every attempt at a message uses the same
/// id, so it is stored once at most. Held in memory only, and dropped when the account changes.
class ChatOutboxCubit extends Cubit<List<OutgoingMessage>> {
  ChatOutboxCubit({required SessionCubit session, required UniStayActions actions, DateTime Function()? clock})
      : _actions = actions,
        _clock = clock ?? DateTime.now,
        _uid = session.state.profile?.id,
        super(const []) {
    _sessionSub = session.stream.listen((s) {
      if (s.profile?.id == _uid) return;
      _uid = s.profile?.id;
      emit(const []);
    });
  }

  final UniStayActions _actions;
  final DateTime Function() _clock;
  String? _uid;
  late final StreamSubscription<SessionState> _sessionSub;

  void send(
    UserProfile me, {
    required String threadId,
    required String propertyId,
    required String propertyTitle,
    required String receiverId,
    required String receiverName,
    required String text,
  }) {
    final clean = text.trim();
    if (clean.isEmpty) return;
    final message = ChatMessage(
      id: ChatMessage.newId(),
      threadId: threadId,
      propertyId: propertyId,
      propertyTitle: propertyTitle,
      senderId: me.id,
      senderName: me.name,
      receiverId: receiverId,
      receiverName: receiverName,
      text: clean,
      createdAt: _clock().millisecondsSinceEpoch,
      read: false,
      pending: true,
    );
    emit([...state, OutgoingMessage(message)]);
    unawaited(_attempt(me, message));
  }

  /// Tries a failed message again. Does nothing while an attempt is under way.
  void retry(UserProfile me, String id) {
    final entry = state.where((o) => o.message.id == id).firstOrNull;
    if (entry == null || !entry.failed || entry.message.senderId != me.id) return;
    // It is sent now: the rules refuse a message that is more than a day old.
    final message = entry.message.copyWith(createdAt: _clock().millisecondsSinceEpoch);
    _replace(OutgoingMessage(message));
    unawaited(_attempt(me, message));
  }

  /// Gives up on a message.
  void discard(String id) => _remove({id});

  /// The server has these messages, whatever became of the attempts.
  void delivered(Set<String> ids) => _remove(ids);

  Future<void> _attempt(UserProfile me, ChatMessage message) async {
    try {
      await _actions.sendMessage(
        me: me,
        id: message.id,
        threadId: message.threadId,
        propertyId: message.propertyId,
        propertyTitle: message.propertyTitle,
        receiverId: message.receiverId,
        receiverName: message.receiverName,
        text: message.text,
      );
      _remove({message.id});
    } catch (e) {
      // Nothing is replaced when the entry is gone: discarded, delivered or another account's.
      _replace(OutgoingMessage(message, failure: e));
    }
  }

  void _replace(OutgoingMessage entry) {
    if (isClosed || !state.any((o) => o.message.id == entry.message.id)) return;
    emit([for (final o in state) o.message.id == entry.message.id ? entry : o]);
  }

  void _remove(Set<String> ids) {
    if (isClosed || !state.any((o) => ids.contains(o.message.id))) return;
    emit([
      for (final o in state)
        if (!ids.contains(o.message.id)) o,
    ]);
  }

  @override
  Future<void> close() {
    _sessionSub.cancel();
    return super.close();
  }
}
