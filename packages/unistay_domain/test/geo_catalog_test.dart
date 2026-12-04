import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

void main() {
  group('haversineKm', () {
    test('one degree of longitude on the equator is about 111.2 km', () {
      expect(haversineKm(0, 0, 0, 1), closeTo(111.19, 0.01));
    });

    test('is zero for the same point and symmetric', () {
      expect(haversineKm(30.0277, 31.2101, 30.0277, 31.2101), 0);
      expect(
        haversineKm(30.0277, 31.2101, 29.9770, 30.9480),
        closeTo(haversineKm(29.9770, 30.9480, 30.0277, 31.2101), 1e-9),
      );
    });

    test('Cairo University to 6th of October University is roughly 25 to 30 km', () {
      final km = haversineKm(30.0277, 31.2101, 29.9770, 30.9480);
      expect(km, greaterThan(25));
      expect(km, lessThan(30));
    });
  });

  group('Catalog.locationOf', () {
    test('returns the listed campus coordinates', () {
      final ainShams = Catalog.locationOf('Ain Shams University');
      expect(ainShams, isNotNull);
      expect(ainShams!.lat, 30.0770);
      expect(ainShams.lng, 31.2850);
    });

    test('is null for unknown names and for the All option', () {
      expect(Catalog.locationOf('Nowhere University'), isNull);
      expect(Catalog.locationOf(Catalog.allUniversities), isNull);
    });

    test('every selectable university has a location', () {
      for (final u in Catalog.selectableUniversities) {
        expect(Catalog.locationOf(u), isNotNull, reason: u);
      }
    });
  });

  group('Catalog.isUniversityEmail', () {
    test('accepts the listed domains and their subdomains, any case', () {
      expect(Catalog.isUniversityEmail('sara@cu.edu.eg'), isTrue);
      expect(Catalog.isUniversityEmail('Sara@CU.EDU.EG'), isTrue);
      expect(Catalog.isUniversityEmail('sara@eng.cu.edu.eg'), isTrue);
      expect(Catalog.isUniversityEmail('sara@student.o6u.edu.eg'), isTrue);
      expect(Catalog.isUniversityEmail('sara@msa.edu.eg'), isTrue);
      expect(Catalog.isUniversityEmail('sara@asu.edu.eg'), isTrue);
    });

    test('rejects the domain of a university that is not listed', () {
      expect(Catalog.isUniversityEmail('sara@futa.edu.ng'), isFalse);
      expect(Catalog.isUniversityEmail('sara@student.futa.edu.ng'), isFalse);
    });

    test('rejects look-alike and spoofed domains', () {
      expect(Catalog.isUniversityEmail('sara@evilcu.edu.eg'), isFalse);
      expect(Catalog.isUniversityEmail('sara@notmsa.edu.eg'), isFalse);
      expect(Catalog.isUniversityEmail('sara@cu.edu.eg.evil.com'), isFalse);
      expect(Catalog.isUniversityEmail('sara@cu.edu.eg@evil.com'), isFalse);
      expect(Catalog.isUniversityEmail('sara@cu-edu-eg'), isFalse);
      expect(Catalog.isUniversityEmail('sara@cu.edu.egx'), isFalse);
      expect(Catalog.isUniversityEmail('sara@cu_x.edu.eg'), isFalse);
    });

    test('rejects other providers and malformed input', () {
      expect(Catalog.isUniversityEmail('sara@gmail.com'), isFalse);
      expect(Catalog.isUniversityEmail('cu.edu.eg'), isFalse);
      expect(Catalog.isUniversityEmail(''), isFalse);
    });
  });
}
