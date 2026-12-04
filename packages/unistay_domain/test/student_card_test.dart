import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

void main() {
  test('a student card reads its five fields', () {
    final card = StudentCard.fromMap('s1', const {
      'name': 'Sara Adel',
      'avatarUrl': 'https://pictures.test/sara.jpg',
      'university': 'Cairo University, Giza',
      'memberSince': 1757930400000,
      'verified': true,
    });
    expect(card.id, 's1');
    expect(card.name, 'Sara Adel');
    expect(card.avatarUrl, 'https://pictures.test/sara.jpg');
    expect(card.university, 'Cairo University, Giza');
    expect(card.memberSince, 1757930400000);
    expect(card.verified, isTrue);
  });

  test('a missing or wrongly typed field reads as empty, and never as verified', () {
    final card = StudentCard.fromMap('s1', const {'avatarUrl': 7, 'memberSince': 'last year', 'verified': 'true'});
    expect(card.name, '');
    expect(card.avatarUrl, isNull);
    expect(card.university, '');
    expect(card.memberSince, 0);
    expect(card.verified, isFalse);
  });
}
