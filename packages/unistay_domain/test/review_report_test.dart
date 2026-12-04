import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

const _stored = {
  'reviewId': 'p1__s2',
  'propertyId': 'p1',
  'authorId': 's2',
  'reporterId': 'll1',
  'text': 'Rude words.',
  'reason': 'Spam or scam',
  'status': 'open',
  'createdAt': 1000,
};

Review _review({String id = 'p1__s2', String userId = 's2', String comment = 'Rude words.'}) => Review(
      id: id,
      propertyId: 'p1',
      userId: userId,
      userName: 'Omar',
      rating: 1,
      categories: const ReviewCategories.uniform(1),
      comment: comment,
      createdAt: 1,
    );

void main() {
  test('a stored report is read and written back unchanged', () {
    final report = ReviewReport.fromMap('p1__s2__ll1', _stored);

    expect(report.id, ReviewReport.idFor('p1__s2', 'll1'));
    expect(report.isOpen, isTrue);
    expect(report.toMap(), _stored);
    expect(ReviewReport.fromMap('x', {..._stored, 'status': 'resolved'}).isOpen, isFalse);
  });

  test('it is about the review it copied, not a later one under the same id', () {
    final report = ReviewReport.fromMap('p1__s2__ll1', _stored);

    expect(report.isAbout(_review()), isTrue);
    expect(report.isAbout(_review(comment: 'A new review.')), isFalse);
    expect(report.isAbout(_review(userId: 's3')), isFalse);
    expect(report.isAbout(_review(id: 'p1__s3')), isFalse);
  });

  test('its admin action keeps its stored value', () {
    expect(AdminAction.fromValue('review_report_dismissed'), AdminAction.reviewReportDismissed);
  });
}
