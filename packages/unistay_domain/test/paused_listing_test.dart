import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

Property _listing({bool paused = false, bool hidden = false, bool overPlan = false, String id = 'p'}) =>
    Property.fromMap(id, {
      'title': 'Room',
      'type': 'Private Room',
      'monthlyRent': 3000,
      'availability': 'Available',
      'availableBeds': 2,
      'rooms': 2,
      'pausedByOwner': paused,
      'hidden': hidden,
      // The server's pause for being over the plan (functions/lib/billing-calls.js).
      if (overPlan) 'paused': true,
    });

void main() {
  test('a pause is read, written and kept by a landlord edit', () {
    final paused = _listing(paused: true);
    expect(paused.pausedByOwner, isTrue);
    expect(paused.toMap()['pausedByOwner'], isTrue);
    expect(paused.toEditableMap()['pausedByOwner'], isTrue, reason: 'an edit must not undo a pause');
    expect(Property.fromMap('p', paused.toMap()).pausedByOwner, isTrue);
    expect(_listing().pausedByOwner, isFalse);
    expect(Property.fromMap('old', {'title': 'No field'}).pausedByOwner, isFalse);
  });

  test('the owner\'s pause is apart from the server\'s pause for being over the plan', () {
    final overPlan = _listing(overPlan: true);
    expect(overPlan.paused, isTrue);
    expect(overPlan.pausedByOwner, isFalse);
    expect(overPlan.toEditableMap().containsKey('paused'), isFalse, reason: 'only the server writes it');
    expect(_listing(paused: true).paused, isFalse);
  });

  test('students are kept from a paused, a hidden or an over-the-plan listing, and not from another', () {
    expect(_listing().hiddenFromStudents, isFalse);
    expect(_listing(paused: true).hiddenFromStudents, isTrue);
    expect(_listing(hidden: true).hiddenFromStudents, isTrue);
    expect(_listing(overPlan: true).hiddenFromStudents, isTrue);
    expect(_listing(paused: true).hidden, isFalse, reason: 'a pause is not the server\'s mark');
  });

  test('copyWith can pause and resume', () {
    expect(_listing().copyWith(pausedByOwner: true).pausedByOwner, isTrue);
    expect(_listing(paused: true).copyWith(pausedByOwner: false).pausedByOwner, isFalse);
    expect(_listing(paused: true).copyWith(views: 3).pausedByOwner, isTrue);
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
