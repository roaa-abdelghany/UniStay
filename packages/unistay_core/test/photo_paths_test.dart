import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/src/firebase/photo_paths.dart';

bool _owned(String fullPath,
        {String landlordId = 'll1', String bucket = 'unistay.appspot.com', String appBucket = 'unistay.appspot.com'}) =>
    isOwnedListingPhoto(
      bucket: bucket,
      appBucket: appBucket,
      fullPath: fullPath,
      landlordId: landlordId,
    );

void main() {
  group('isOwnedListingPhoto', () {
    test('allows a photo directly inside the owner\'s folder in this app\'s bucket', () {
      expect(_owned('property_photos/ll1/1700_flat.jpg'), isTrue);
    });

    test('refuses another landlord\'s folder', () {
      expect(_owned('property_photos/ll2/1700_flat.jpg'), isFalse);
      expect(_owned('property_photos/ll10/1700_flat.jpg'), isFalse);
    });

    test('refuses a nested path inside the owner\'s folder', () {
      expect(_owned('property_photos/ll1/sub/1700_flat.jpg'), isFalse);
    });

    test('refuses traversal segments', () {
      expect(_owned('property_photos/ll1/../ll2/1700_flat.jpg'), isFalse);
      expect(_owned('property_photos/ll1/..'), isFalse);
      expect(_owned('property_photos/ll1/.'), isFalse);
      expect(_owned('property_photos/../ll2/1700_flat.jpg', landlordId: '..'), isFalse);
    });

    test('refuses an empty, dotted or slashed owner id', () {
      expect(_owned('property_photos//1700_flat.jpg', landlordId: ''), isFalse);
      expect(_owned('property_photos/./1700_flat.jpg', landlordId: '.'), isFalse);
      expect(_owned('property_photos/a/b/1700_flat.jpg', landlordId: 'a/b'), isFalse);
    });

    test('refuses an empty file name and anything outside property_photos', () {
      expect(_owned('property_photos/ll1/'), isFalse);
      expect(_owned('users/ll1/avatar.jpg'), isFalse);
      expect(_owned('property_photos_evil/ll1/x.jpg'), isFalse);
    });

    test('refuses an object in another bucket', () {
      expect(_owned('property_photos/ll1/x.jpg', bucket: 'other.appspot.com'), isFalse);
    });
  });
}
