import 'package:flutter/foundation.dart';

import 'picked_copies_stub.dart' if (dart.library.io) 'picked_copies_io.dart' as files;

/// Deletes the copies the image picker made at [paths], once their contents have been read. Only on
/// phones: there the picker hands over copies of its own in the app's temporary storage, while
/// elsewhere a path may be the person's own file (desktop) or no file at all (web).
Future<void> deletePickedCopies(Iterable<String> paths) async {
  if (kIsWeb) return;
  if (defaultTargetPlatform != TargetPlatform.android && defaultTargetPlatform != TargetPlatform.iOS) return;
  for (final path in paths) {
    await files.deletePickedCopy(path);
  }
}
