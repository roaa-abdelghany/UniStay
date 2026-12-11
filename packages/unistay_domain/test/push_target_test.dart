import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

void main() {
  const targets = [
    PushTarget(kind: PushKind.message, uid: 'uidA', id: 'listing-1__uidA__uidB'),
    PushTarget(kind: PushKind.booking, uid: 'uidA', id: 'AbC123'),
    PushTarget(kind: PushKind.verification, uid: 'uidA'),
    PushTarget(kind: PushKind.listings, uid: 'uidA'),
    PushTarget(kind: PushKind.room, uid: 'uidA'),
    PushTarget(kind: PushKind.inbox, uid: 'uidA'),
  ];

  test('a target survives the payload and the route', () {
    for (final target in targets) {
      expect(PushTarget.fromData(target.toData()), target);
      final route = Uri.parse(target.location);
      expect(route.path, '/open');
      expect(route.hasAuthority || route.hasScheme, isFalse);
      expect(PushTarget.fromData(route.queryParameters), target);
    }
  });

  test('anything that is not a known kind with plain ids is refused', () {
    const refused = <Map<String, Object?>>[
      {},
      {'kind': 'url', 'uid': 'a'},
      {'url': 'https://evil.test', 'uid': 'a'},
      {'kind': 'booking', 'uid': 'a'},
      {'kind': 'booking', 'uid': 'a', 'id': '../admin'},
      {'kind': 'booking', 'uid': 'a', 'id': 'https://evil.test'},
      {'kind': 'booking', 'uid': 'a', 'id': 'b?x=1'},
      {'kind': 'booking', 'uid': '', 'id': 'b'},
      {'kind': 'booking', 'uid': 'a/b', 'id': 'b'},
      {'kind': 'booking', 'uid': 5, 'id': 'b'},
      {'kind': 'booking', 'uid': 'a', 'id': 7},
      {'kind': 'message', 'uid': 'a', 'id': 'listing'},
      {'kind': 'message', 'uid': 'a', 'id': 'listing__a'},
      {'kind': 'message', 'uid': 'a', 'id': 'listing____a'},
      // Someone else's conversation.
      {'kind': 'message', 'uid': 'a', 'id': 'listing__b__c'},
      // The receiver is one of the two, not the listing.
      {'kind': 'message', 'uid': 'listing', 'id': 'listing__b__c'},
    ];
    for (final data in refused) {
      expect(PushTarget.fromData(data), isNull, reason: '$data');
    }
  });

  test('an id is not carried where none is meant', () {
    expect(PushTarget.fromData({'kind': 'verification', 'uid': 'a', 'id': 'x'}),
        const PushTarget(kind: PushKind.verification, uid: 'a'));
  });
}
