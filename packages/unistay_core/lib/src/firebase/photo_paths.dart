/// Whether a Storage object may be deleted together with a listing owned by [landlordId].
///
/// Only an object in this app's own bucket, directly inside that landlord's photo folder
/// (`property_photos/{landlordId}/{one file name}`), qualifies. Another landlord's folder,
/// a nested path, a `..` segment, an empty or unsafe owner id, or another bucket is refused,
/// so a crafted listing photo URL cannot make the client delete someone else's file.
bool isOwnedListingPhoto({
  required String bucket,
  required String appBucket,
  required String fullPath,
  required String landlordId,
}) {
  if (bucket != appBucket) return false;
  if (landlordId.isEmpty || landlordId == '.' || landlordId == '..' || landlordId.contains('/')) {
    return false;
  }
  final prefix = 'property_photos/$landlordId/';
  if (!fullPath.startsWith(prefix)) return false;
  final name = fullPath.substring(prefix.length);
  return name.isNotEmpty && name != '.' && name != '..' && !name.contains('/');
}
