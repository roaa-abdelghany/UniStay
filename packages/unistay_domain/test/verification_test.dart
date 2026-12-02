import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

void main() {
  test('documents may be sent without a record, after being asked again or turned down, or once expired', () {
    expect(
      VerificationStatus.values.where((s) => s.canSubmit),
      [
        VerificationStatus.none,
        VerificationStatus.resubmit,
        VerificationStatus.rejected,
        VerificationStatus.expired,
      ],
    );
  });

  test('an expired approval is read from the record and can only be approved again', () {
    expect(VerificationStatus.fromValue('expired'), VerificationStatus.expired);
    expect(VerificationStatus.expired.decisions, [VerificationStatus.approved]);
    expect(VerificationStatus.expired.needsNote, isFalse);
    // No administrator decides that something expired.
    for (final status in VerificationStatus.values) {
      expect(status.decisions, isNot(contains(VerificationStatus.expired)), reason: status.value);
    }
  });

  group("when a student's approval ends", () {
    int end(DateTime approvedAt) => Verification.approvalEnd(UserRole.student, approvedAt);
    // 1 October is in Cairo's summer time (UTC+3), so it begins at 21:00 UTC the day before.
    int october(int year) => DateTime.utc(year, 9, 30, 21).millisecondsSinceEpoch;

    // The same cases are in functions/test/verification.test.js.
    final cases = {
      DateTime.utc(2026, 1, 15, 12): 2026,
      DateTime.utc(2026, 6, 30, 12): 2026,
      // 2 August is 60 days before 1 October; 3 August is 59.
      DateTime.utc(2026, 8, 2, 12): 2026,
      DateTime.utc(2026, 8, 3, 12): 2027,
      // The day is the one in Cairo: 21:00 UTC on 2 August is 3 August there.
      DateTime.utc(2026, 8, 2, 20, 59, 59): 2026,
      DateTime.utc(2026, 8, 2, 21): 2027,
      DateTime.utc(2026, 9, 30, 12): 2027,
      DateTime.utc(2026, 10, 1, 12): 2027,
      DateTime.utc(2026, 11, 30, 12): 2027,
      // New Year in Cairo while it is still December in UTC.
      DateTime.utc(2026, 12, 31, 22, 30): 2027,
      DateTime.utc(2027, 8, 2, 12): 2027,
      DateTime.utc(2027, 8, 3, 12): 2028,
      DateTime.utc(2028, 8, 2, 12): 2028,
    };

    test('it is the start in Cairo of the next 1 October at least 60 days away', () {
      cases.forEach((approvedAt, year) {
        expect(end(approvedAt), october(year), reason: '$approvedAt');
      });
    });

    test('the time zone of the instant given does not matter', () {
      expect(end(DateTime.utc(2026, 8, 2, 21).toLocal()), october(2027));
    });

    test('on every day of two years it is a 1 October between 59 full days and 14 months ahead', () {
      for (var day = 0; day < 731; day++) {
        // The last moment of a Cairo day leaves the least time.
        final at = cairoStartOf(DateTime.utc(2026, 1, day + 2)).subtract(const Duration(milliseconds: 1));
        final stop = DateTime.fromMillisecondsSinceEpoch(end(at), isUtc: true);
        expect(stop.difference(at).inDays, greaterThanOrEqualTo(59), reason: '$at');
        expect(stop.difference(at).inDays, lessThan(60 + 366), reason: '$at');
        expect((cairoDate(stop).month, cairoDate(stop).day), (DateTime.october, 1), reason: '$at');
      }
    });

    test("a landlord's approval does not end", () {
      expect(Verification.approvalEnd(UserRole.landlord, DateTime.utc(2026, 1, 15)), 0);
    });
  });

  test('a Cairo day begins at 22:00 UTC the day before in winter and 21:00 in summer', () {
    expect(cairoStartOf(DateTime.utc(2026, 1, 10)), DateTime.utc(2026, 1, 9, 22));
    expect(cairoStartOf(DateTime.utc(2026, 10, 1)), DateTime.utc(2026, 9, 30, 21));
  });

  test('an approval lapses at its end, before anyone marks it', () {
    const end = 1000000;
    Verification record(VerificationStatus status, {int expiresAt = end}) =>
        Verification(userId: 'u1', role: UserRole.student, status: status, expiresAt: expiresAt);

    final approved = record(VerificationStatus.approved);
    expect(approved.statusAt(end - 1), VerificationStatus.approved);
    expect(approved.hasLapsed(end - 1), isFalse);
    expect(approved.statusAt(end), VerificationStatus.expired);
    expect(approved.hasLapsed(end), isTrue);
    expect(record(VerificationStatus.approved, expiresAt: 0).statusAt(end * 10), VerificationStatus.approved);
    // Only an approval lapses.
    for (final status in [VerificationStatus.revoked, VerificationStatus.pending, VerificationStatus.expired]) {
      expect(record(status).statusAt(end * 10), status);
      expect(record(status).hasLapsed(end * 10), isFalse);
    }
  });

  test('the end is stored only when there is one, so a submission never carries it', () {
    const plain = Verification(userId: 'u1', role: UserRole.student, status: VerificationStatus.pending);
    expect(plain.toMap().containsKey('expiresAt'), isFalse);
    expect(Verification.fromMap('u1', plain.toMap()).expiresAt, 0);
    const dated = Verification(
        userId: 'u1', role: UserRole.student, status: VerificationStatus.approved, expiresAt: 1790000000000);
    expect(dated.toMap()['expiresAt'], 1790000000000);
    expect(Verification.fromMap('u1', dated.toMap()).expiresAt, 1790000000000);
  });

  test('documents count as deleted when none are left of a submission decided on long ago', () {
    const day = 86400000;
    const submitted = 100 * day;
    Verification record({
      VerificationStatus status = VerificationStatus.approved,
      List<String> documents = const [],
      int reviewedAt = submitted + day,
    }) =>
        Verification(
          userId: 'u1',
          role: UserRole.student,
          status: status,
          documents: documents,
          submittedAt: submitted,
          reviewedAt: reviewedAt,
        );
    const later = submitted + 31 * day;

    for (final status in [
      VerificationStatus.approved,
      VerificationStatus.rejected,
      VerificationStatus.resubmit,
      VerificationStatus.revoked,
      VerificationStatus.expired,
    ]) {
      expect(record(status: status).documentsDeletedBy(later), isTrue, reason: status.value);
    }
    expect(record().documentsDeletedBy(submitted + 29 * day), isFalse);
    expect(record(documents: ['verification_docs/u1/a.jpg']).documentsDeletedBy(later), isFalse);
    expect(record(status: VerificationStatus.pending, reviewedAt: 0).documentsDeletedBy(later), isFalse);
    // Made by an administrator alone: nothing was ever sent.
    expect(record(reviewedAt: submitted).documentsDeletedBy(later), isFalse);
  });

  test('a student shows enrolment or a student ID; a landlord a national ID and the right to rent', () {
    const enrolment = VerificationDocumentKind.enrolment;
    const studentId = VerificationDocumentKind.studentId;
    const nationalId = VerificationDocumentKind.nationalId;
    const rent = VerificationDocumentKind.rightToRent;
    bool student(List<VerificationDocumentKind> k) => VerificationDocumentKind.complete(UserRole.student, k);
    bool landlord(List<VerificationDocumentKind> k) => VerificationDocumentKind.complete(UserRole.landlord, k);

    expect(student([enrolment]), isTrue);
    expect(student([studentId]), isTrue);
    expect(student([]), isFalse);
    expect(student([nationalId, rent]), isFalse);
    expect(landlord([nationalId, rent]), isTrue);
    expect(landlord([nationalId]), isFalse);
    expect(landlord([rent, rent]), isFalse);
    expect(landlord([enrolment, studentId]), isFalse);
  });

  test('a document path is one plainly named file in the account\'s own folder', () {
    expect(Verification.isDocumentPath('verification_docs/u1/student-id-1-0.jpg', 'u1'), isTrue);
    for (final path in [
      'verification_docs/u2/id.jpg',
      'verification_docs/u1/../u2/id.jpg',
      'verification_docs/u1/..',
      'verification_docs/u1/',
      'verification_docs/u1/a/b.jpg',
      'property_photos/u1/id.jpg',
      'National ID',
    ]) {
      expect(Verification.isDocumentPath(path, 'u1'), isFalse, reason: path);
    }
    expect(Verification.isDocumentPath('verification_docs//id.jpg', ''), isFalse);
  });

  test('the file name says what a document is', () {
    for (final kind in VerificationDocumentKind.values) {
      expect(Verification.kindOf('verification_docs/u1/${kind.value}-17-0.jpg'), kind);
    }
    expect(Verification.kindOf('verification_docs/u1/scan.jpg'), isNull);
  });

  test('warnings of a reused phone or document read the stored lists, of either kind or both', () {
    final both = VerificationFlags.fromMap('u1', {
      'samePhone': ['u2'],
      'sameDocument': ['u2', 'u3'],
    });
    expect(both.userId, 'u1');
    expect(both.samePhone, ['u2']);
    expect(both.sameDocument, ['u2', 'u3']);
    expect(both.isEmpty, isFalse);
    expect(VerificationFlags.fromMap('u1', {'samePhone': ['u2']}).isEmpty, isFalse);
    expect(VerificationFlags.fromMap('u1', {'sameDocument': ['u2']}).isEmpty, isFalse);
    expect(VerificationFlags.fromMap('u1', {'samePhone': <String>[], 'sameDocument': null}).isEmpty, isTrue);
  });
}
