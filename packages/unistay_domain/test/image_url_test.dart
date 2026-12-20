import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

void main() {
  const original = 'https://res.cloudinary.com/demo/image/upload/v1700000000/property_photos/u1/a.jpg';

  group('ImageUrl.thumbnail', () {
    test('asks Cloudinary for a copy of the next width up', () {
      expect(ImageUrl.thumbnail(original, 300),
          'https://res.cloudinary.com/demo/image/upload/w_320,c_limit,q_auto,f_auto/v1700000000/property_photos/u1/a.jpg');
      expect(ImageUrl.thumbnail(original, 1), contains('w_160,'));
      expect(ImageUrl.thumbnail(original, 700), contains('w_720,'));
    });

    test('never asks for more than the largest width', () {
      expect(ImageUrl.thumbnail(original, 5000), contains('w_1600,'));
    });

    test('leaves a link that already has a transformation, and links it cannot resize', () {
      const resized = 'https://res.cloudinary.com/demo/image/upload/w_100,c_fill/v1/a.jpg';
      expect(ImageUrl.thumbnail(resized, 300), resized);
      const firebase = 'https://firebasestorage.googleapis.com/v0/b/x/o/property_photos%2Fu1%2Fa.jpg?alt=media';
      expect(ImageUrl.thumbnail(firebase, 300), firebase);
      expect(ImageUrl.thumbnail('', 300), '');
      expect(ImageUrl.thumbnail('https://example.com/res.cloudinary.com/demo/image/upload/a.jpg', 300),
          'https://example.com/res.cloudinary.com/demo/image/upload/a.jpg');
    });

    test('a video link is not touched', () {
      const video = 'https://res.cloudinary.com/demo/video/upload/v1/property_videos/u1/t.mp4';
      expect(ImageUrl.thumbnail(video, 300), video);
    });
  });
}
