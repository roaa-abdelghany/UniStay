import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

Map<String, dynamic> _stored({Object? hidden}) => {
      'title': 'Flat',
      'landlordId': 'll1',
      if (hidden != null) 'hidden': hidden,
    };

void main() {
  test('a listing is hidden only when it is stored as true', () {
    expect(Property.fromMap('p', _stored(hidden: true)).hidden, isTrue);
    for (final shown in <Object?>[null, false, 'true', 1]) {
      expect(Property.fromMap('p', _stored(hidden: shown)).hidden, isFalse, reason: '$shown');
    }
  });

  test('no listing write carries the mark: only the server writes it', () {
    final listing = Property.fromMap('p', _stored(hidden: true));
    expect(listing.toMap().containsKey('hidden'), isFalse);
    // An edit, one that leaves the beds alone, and so the photos and availability with them.
    expect(listing.toEditableMap().containsKey('hidden'), isFalse);
    expect(listing.toEditableMap(keepBeds: true).containsKey('hidden'), isFalse);
    expect(Property.serverManagedKeys, contains('hidden'));
  });

  test('a copy keeps the mark unless told otherwise', () {
    final listing = Property.fromMap('p', _stored(hidden: true));
    expect(listing.copyWith(views: 3).hidden, isTrue);
    expect(listing.copyWith(hidden: false).hidden, isFalse);
  });

  test('only a withdrawn or expired approval hides listings: never having one does not', () {
    expect([
      for (final s in VerificationStatus.values)
        if (s.hidesListings) s,
    ], [VerificationStatus.revoked, VerificationStatus.expired]);
  });

  test('the reasons are the suspension, the withdrawn or expired approval, or both', () {
    List<HiddenReason> of(bool suspended, VerificationStatus status) =>
        HiddenReason.of(isSuspended: suspended, status: status);

    expect(of(false, VerificationStatus.none), isEmpty);
    expect(of(false, VerificationStatus.rejected), isEmpty);
    expect(of(true, VerificationStatus.approved), [HiddenReason.suspended]);
    expect(of(false, VerificationStatus.revoked), [HiddenReason.revoked]);
    expect(of(true, VerificationStatus.revoked), [HiddenReason.suspended, HiddenReason.revoked]);
    expect(of(false, VerificationStatus.expired), [HiddenReason.expired]);
    expect(of(true, VerificationStatus.expired), [HiddenReason.suspended, HiddenReason.expired]);
  });
}
