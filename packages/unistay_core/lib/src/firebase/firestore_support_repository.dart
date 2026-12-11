import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// Tickets in `supportTickets/{id}`, their messages under each (firestore.rules).
class FirestoreSupportRepository implements SupportRepository {
  FirestoreSupportRepository([FirebaseFirestore? firestore]) : _injected = firestore;
  final FirebaseFirestore? _injected;

  CollectionReference<Map<String, dynamic>> get _tickets =>
      (_injected ?? FirebaseFirestore.instance).collection('supportTickets');

  static int get _now => DateTime.now().millisecondsSinceEpoch;

  static String _clip(String text, int max) {
    final runes = text.trim().runes;
    return runes.length > max ? String.fromCharCodes(runes.take(max)) : text.trim();
  }

  static List<SupportTicket> _list(QuerySnapshot<Map<String, dynamic>> s) =>
      [for (final d in s.docs) SupportTicket.fromMap(d.id, d.data())];

  @override
  Stream<List<SupportTicket>> watchMine(String uid) =>
      _tickets.where('userId', isEqualTo: uid).orderBy('updatedAt', descending: true).limit(50).snapshots().map(_list);

  @override
  Stream<List<SupportTicket>> watchAll() =>
      _tickets.orderBy('updatedAt', descending: true).limit(100).snapshots().map(_list);

  @override
  Stream<SupportTicket?> watch(String ticketId) => _tickets.doc(ticketId).snapshots().map((d) {
        final data = d.data();
        return data == null ? null : SupportTicket.fromMap(d.id, data);
      });

  @override
  Stream<List<SupportMessage>> watchMessages(String ticketId) => _tickets
      .doc(ticketId)
      .collection('messages')
      .orderBy('createdAt')
      .limitToLast(500)
      .snapshots()
      .map((s) => [for (final d in s.docs) SupportMessage.fromMap(d.id, d.data())]);

  static Map<String, Object> _message(String senderId, String text, bool fromSupport, int at) =>
      {'senderId': senderId, 'fromSupport': fromSupport, 'text': text, 'createdAt': at};

  @override
  Future<String> open(
      {required UserProfile me,
      required SupportCategory category,
      required String subject,
      required String text}) async {
    final ticket = _tickets.doc();
    final clean = _clip(text, SupportTicket.maxText);
    final at = _now;
    final batch = ticket.firestore.batch()
      ..set(ticket, {
        'userId': me.id,
        'userName': _clip(me.name, 100),
        'role': me.isLandlord ? 'landlord' : 'student',
        'subject': _clip(subject, SupportTicket.maxSubject),
        'category': category.name,
        'status': SupportStatus.open.name,
        'createdAt': at,
        'updatedAt': at,
        'lastMessage': _clip(clean, SupportTicket.maxPreview),
        'fromSupport': false,
        'unread': false,
      })
      ..set(ticket.collection('messages').doc(), _message(me.id, clean, false, at));
    await batch.commit();
    return ticket.id;
  }

  @override
  Future<void> send(String ticketId,
      {required String senderId, required String text, required bool fromSupport}) async {
    final ticket = _tickets.doc(ticketId);
    final clean = _clip(text, SupportTicket.maxText);
    if (clean.isEmpty) return;
    final at = _now;
    final batch = ticket.firestore.batch()
      ..set(ticket.collection('messages').doc(), _message(senderId, clean, fromSupport, at))
      ..update(ticket, {
        'updatedAt': at,
        'lastMessage': _clip(clean, SupportTicket.maxPreview),
        'fromSupport': fromSupport,
        'status': (fromSupport ? SupportStatus.answered : SupportStatus.open).name,
        'unread': fromSupport,
      });
    await batch.commit();
  }

  @override
  Future<void> setClosed(String ticketId, bool closed) => _tickets.doc(ticketId).update({
        'status': (closed ? SupportStatus.closed : SupportStatus.open).name,
        'updatedAt': _now,
      });

  @override
  Future<void> markRead(String ticketId) => _tickets.doc(ticketId).update({'unread': false});
}
