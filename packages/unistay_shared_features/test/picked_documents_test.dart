// The image picker's copies of identity documents do not stay on the device.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

void main() {
  late Directory cache;

  setUp(() => cache = Directory.systemTemp.createTempSync('picked'));
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    if (cache.existsSync()) cache.deleteSync(recursive: true);
  });

  File make(String path) => File('${cache.path}/$path')
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync([1, 2, 3]);

  test('on Android the scaled copy and the one it was made from are deleted once read', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const folder = '0f8b6c1e-1111-4222-8333-abcdefabcdef';
    final original = make('$folder/card.jpg');
    final scaled = make('scaled_card.jpg');
    final other = make('unrelated/card.jpg');

    final read = await readPickedDocuments([XFile(scaled.path)]);

    expect(read.single.bytes, [1, 2, 3]);
    expect(scaled.existsSync(), isFalse);
    expect(original.existsSync(), isFalse);
    expect(original.parent.existsSync(), isFalse);
    expect(other.existsSync(), isTrue);
  });

  test('every copy goes, those over the limit too, and also when one cannot be read', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final many = [for (var i = 0; i < 6; i++) make('$i.jpg')];
    expect(await readPickedDocuments([for (final f in many) XFile(f.path)]), hasLength(4));
    expect(many.where((f) => f.existsSync()), isEmpty);

    final kept = make('good.jpg');
    await expectLater(
        readPickedDocuments([XFile(kept.path), XFile('${cache.path}/missing.jpg')]), throwsA(anything));
    expect(kept.existsSync(), isFalse);
  });

  test("on a computer the file is the person's own, and stays", () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final own = make('mine.jpg');

    await readPickedDocuments([XFile(own.path)]);

    expect(own.existsSync(), isTrue);
  });
}
