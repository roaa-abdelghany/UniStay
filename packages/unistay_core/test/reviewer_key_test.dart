import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/src/firebase/reviewer_key.dart';

void main() {
  test('the key is the SHA-256 of the lower-case address', () {
    // The same vector as functions/test/reviewers.test.js.
    const expected = '17e92ffbbbfca8445257c3bea9a93166fc597d8de77474772e8920f334b99388';
    expect(reviewerKey('sam@cu.edu.eg'), expected);
    expect(reviewerKey('Sam@CU.edu.eg'), expected);
    expect(reviewerKey('sara@cu.edu.eg'), isNot(expected));
  });
}
