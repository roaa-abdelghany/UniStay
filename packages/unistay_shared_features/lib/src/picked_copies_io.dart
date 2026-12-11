import 'dart:io';

/// A folder the Android picker names with a random id.
final _randomName = RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$');

String _name(FileSystemEntity entry) => entry.uri.pathSegments.lastWhere((s) => s.isNotEmpty);

/// Deletes one copy of the picker's. On Android a scaled picture, `cache/scaled_<name>`, was made
/// from `cache/<random id>/<name>`, which the picker keeps and does not hand over: it goes too.
Future<void> deletePickedCopy(String path) async {
  final file = File(path);
  await _delete(file);
  final name = _name(file);
  if (!name.startsWith('scaled_')) {
    // A picture that needed no scaling is the one in the random folder.
    if (_randomName.hasMatch(_name(file.parent))) await _deleteIfEmpty(file.parent);
    return;
  }
  try {
    await for (final folder in file.parent.list(followLinks: false)) {
      if (folder is! Directory || !_randomName.hasMatch(_name(folder))) continue;
      final original = File('${folder.path}${Platform.pathSeparator}${name.substring('scaled_'.length)}');
      if (await original.exists()) {
        await _delete(original);
        await _deleteIfEmpty(folder);
      }
    }
  } on FileSystemException {
    // The system clears the cache when it needs the room.
  }
}

Future<void> _delete(File file) async {
  try {
    await file.delete();
  } on FileSystemException {
    // Already gone.
  }
}

Future<void> _deleteIfEmpty(Directory folder) async {
  try {
    await folder.delete();
  } on FileSystemException {
    // Not empty, or already gone.
  }
}
