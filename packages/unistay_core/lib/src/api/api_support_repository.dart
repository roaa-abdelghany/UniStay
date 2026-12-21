import 'package:unistay_domain/unistay_domain.dart';

import 'api_client.dart';
import 'api_poll.dart';

/// Support tickets served by the UniStay API (`/v1/support/tickets`), for builds with the `support` area on.
class ApiSupportRepository implements SupportRepository {
  ApiSupportRepository(this._api, {this.listEvery = const Duration(seconds: 30), this.threadEvery = const Duration(seconds: 8)});

  final ApiClient _api;
  final Duration listEvery;
  final Duration threadEvery;

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on ApiException catch (e) {
      throw e.toFailure();
    }
  }

  String _path(String ticketId) => '/v1/support/tickets/${Uri.encodeComponent(ticketId)}';

  SupportTicket _ticket(Object? json) {
    final m = Map<String, dynamic>.from(json as Map);
    return SupportTicket.fromMap('${m['id']}', m);
  }

  Future<List<SupportTicket>> _tickets(String path) => _guard(() async => ((await _api.get(path)) as List).map(_ticket).toList());

  /// The ticket with its messages, or null when there is none for this person. Reading it marks an answer as seen.
  Future<Map<String, dynamic>?> _open(String ticketId) async {
    try {
      return Map<String, dynamic>.from((await _api.get(_path(ticketId))) as Map);
    } on ApiException catch (e) {
      if (e.notFound) return null;
      throw e.toFailure();
    }
  }

  @override
  Stream<List<SupportTicket>> watchMine(String uid) => pollStream(() => _tickets('/v1/support/tickets'), listEvery);

  @override
  Stream<List<SupportTicket>> watchAll() => pollStream(() => _tickets('/v1/admin/support/tickets'), listEvery);

  @override
  Stream<SupportTicket?> watch(String ticketId) => pollStream(() async {
        final r = await _open(ticketId);
        return r == null ? null : _ticket(r['ticket']);
      }, threadEvery);

  @override
  Stream<List<SupportMessage>> watchMessages(String ticketId) => pollStream(() async {
        final list = (await _open(ticketId))?['messages'] as List? ?? const [];
        return [for (final raw in list) SupportMessage.fromMap('${(raw as Map)['id']}', Map<String, dynamic>.from(raw))];
      }, threadEvery);

  @override
  Future<String> open(
          {required UserProfile me, required SupportCategory category, required String subject, required String text}) =>
      _guard(() async {
        final r = await _api.post('/v1/support/tickets', {'category': category.name, 'subject': subject, 'text': text}) as Map;
        return '${r['id']}';
      });

  /// The server knows who is writing and whether they are support.
  @override
  Future<void> send(String ticketId, {required String senderId, required String text, required bool fromSupport}) =>
      _guard(() async {
        await _api.post('${_path(ticketId)}/messages', {'text': text});
      });

  @override
  Future<void> setClosed(String ticketId, bool closed) => _guard(() async {
        await _api.patch(_path(ticketId), {'status': closed ? 'closed' : 'open'});
      });

  @override
  Future<void> markRead(String ticketId) async {
    await _open(ticketId);
  }
}
