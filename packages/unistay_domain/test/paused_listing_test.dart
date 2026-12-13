import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

Property _listing({bool paused = false, bool hidden = false, String id = 'p'}) => Property.fromMap(id, {
      'title': 'Room',
      'type': 'Private Room',
      'monthlyRent': 3000,
      'availability': 'Available',
      'availableBeds': 2,
      'rooms': 2,
      'paused': paused,
      'hidden': hidden,
    });

void main() {
  test('a pause is read, written and kept by a landlord edit', () {
    final paused = _listing(paused: true);
    expect(paused.paused, isTrue);
    expect(paused.toMap()['paused'], isTrue);
    expect(paused.toEditableMap()['paused'], isTrue, reason: 'an edit must not undo a pause');
    expect(Property.fromMap('p', paused.toMap()).paused, isTrue);
    expect(_listing().paused, isFalse);
    expect(Property.fromMap('old', {'title': 'No field'}).paused, isFalse);
  });

  test('students are kept from a paused or a hidden listing, and not from another', () {
    expect(_listing().hiddenFromStudents, isFalse);
    expect(_listing(paused: true).hiddenFromStudents, isTrue);
    expect(_listing(hidden: true).hiddenFromStudents, isTrue);
    expect(_listing(paused: true).hidden, isFalse, reason: 'a pause is not the server\'s mark');
  });

  test('copyWith can pause and resume', () {
    expect(_listing().copyWith(paused: true).paused, isTrue);
    expect(_listing(paused: true).copyWith(paused: false).paused, isFalse);
    expect(_listing(paused: true).copyWith(views: 3).paused, isTrue);
  });

  test('recommendations leave a paused listing out', () {
    final shown = [_listing(id: 'a'), _listing(id: 'b', paused: true), _listing(id: 'c', hidden: true)];
    final ids = [
      for (final r in computeRecommendations(
        const UserProfile(id: 'u', name: 'U', email: 'u@x', role: UserRole.student, phone: ''),
        shown,
        limit: 10,
      ))
        r.propertyId,
    ];
    expect(ids, ['a']);
  });
}
