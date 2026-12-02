// ignore_for_file: subtype_of_sealed_class

import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';

// What a listing photo is uploaded with, against stand-ins for the few Storage calls made.

class _Db implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Records what is uploaded. The upload itself is refused, which ends the call after it.
class _Storage implements FirebaseStorage {
  SettableMetadata? metadata;

  @override
  Reference ref([String? path]) => _Ref(this);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Ref implements Reference {
  _Ref(this.storage);

  @override
  final _Storage storage;

  @override
  UploadTask putData(Uint8List data, [SettableMetadata? metadata]) {
    storage.metadata = metadata;
    throw StateError('stop');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('a listing photo may be cached for a year, as it never changes under its address', () async {
    final storage = _Storage();
    final repo = FirestorePropertyRepository(db: _Db(), storage: storage);

    await expectLater(
        repo.uploadPhoto(landlordId: 'l', bytes: [1, 2, 3], fileName: 'room.jpg'), throwsStateError);

    expect(storage.metadata!.cacheControl, 'public, max-age=31536000, immutable');
    expect(storage.metadata!.contentType, 'image/jpeg');
  });
}
