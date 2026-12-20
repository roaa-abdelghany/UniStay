/// Smaller copies of a stored picture, for cards and lists.
///
/// A Cloudinary picture can be asked for at any size by adding a transformation to its link
/// (`.../upload/w_480,c_limit,q_auto,f_auto/...`): the card downloads a few KB instead of the original. Any other
/// link (Firebase Storage, a link typed in long ago) is returned as it is, so nothing breaks while both are in use.
abstract final class ImageUrl {
  /// The widths a thumbnail is asked for, so a few cached copies serve every card.
  static const List<int> widths = [160, 320, 480, 720, 1080, 1600];

  static final RegExp _cloudinary = RegExp(r'^(https://res\.cloudinary\.com/[^/]+/image/upload/)(?!.*?(?:^|/)(?:w_|c_|f_|q_))(.+)$');

  /// The link to a picture at least [width] pixels wide, or [url] itself when it cannot be resized.
  static String thumbnail(String url, int width) {
    final m = _cloudinary.firstMatch(url);
    if (m == null) return url;
    final rest = m.group(2)!;
    // A link that already carries a transformation (w_, c_, f_, q_ ... before the version or the folder) stays.
    if (RegExp(r'^[a-z]{1,3}_[^/]*/').hasMatch(rest)) return url;
    final w = widths.firstWhere((x) => x >= width, orElse: () => widths.last);
    return '${m.group(1)}w_$w,c_limit,q_auto,f_auto/$rest';
  }
}
