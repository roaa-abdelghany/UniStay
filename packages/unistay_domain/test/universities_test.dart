import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

void main() {
  group('the list of universities', () {
    test('has every kind, no duplicate names, and a position inside Egypt for each', () {
      final names = Catalog.selectableUniversities;
      expect(names.length, greaterThan(100));
      expect(names.toSet().length, names.length);
      expect({for (final n in names) Catalog.kindOf(n)}, Catalog.universityKinds.toSet());
      for (final n in names) {
        final at = Catalog.locationOf(n)!;
        expect(at.lat, inInclusiveRange(21.5, 32), reason: n);
        expect(at.lng, inInclusiveRange(24.5, 37), reason: n);
        expect(Catalog.arabicNameOf(n), isNotEmpty, reason: n);
      }
    });

    test('the first four keep their place and their mail domain', () {
      expect(Catalog.selectableUniversities.take(4), [
        'Cairo University, Giza',
        '6th of October University',
        'MSA University, October',
        'Ain Shams University',
      ]);
      expect(Catalog.defaultUniversity, '6th of October University');
      expect(Catalog.isUniversityEmail('a@cu.edu.eg'), isTrue);
    });

    test('a student mail of a newer university counts, an unknown or spoofed one does not', () {
      expect(Catalog.isUniversityEmail('a@alexu.edu.eg'), isTrue);
      expect(Catalog.isUniversityEmail('a@student.guc.edu.eg'), isTrue);
      expect(Catalog.isUniversityEmail('a@evilguc.edu.eg'), isFalse);
      expect(Catalog.isUniversityEmail('a@gmail.com'), isFalse);
      // A university with no known domain adds none (an empty domain would accept every address).
      expect(Catalog.isUniversityEmail('a@.edu.eg'), isFalse);
      expect(Catalog.isUniversityEmail('a@'), isFalse);
    });

    test('an unknown name has no kind, position or Arabic name', () {
      expect(Catalog.kindOf('Nowhere University'), isNull);
      expect(Catalog.arabicNameOf('Nowhere University'), isNull);
      expect(Catalog.locationOf('Nowhere University'), isNull);
    });

    test('the extra facilities do not repeat the main ones', () {
      final main = Catalog.amenities.map((a) => a.id).toSet();
      expect(Catalog.extraAmenityArabic.keys.toSet().intersection(main), isEmpty);
    });
  });
}
