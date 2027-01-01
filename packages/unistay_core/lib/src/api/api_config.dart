/// Which parts of the app talk to the new UniStay API instead of Firebase.
///
/// Other data areas are off by default. Firebase account sign-in and the admin-access check still require the API URL.
/// Set it at build time, for example
///
///     flutter run --dart-define=UNISTAY_API_URL=https://api.example.com --dart-define=UNISTAY_API_AREAS=listings
///
/// An area is moved by listing its name in `UNISTAY_API_AREAS` (comma separated). Going back is one build without it.
/// Sign-in stays with Firebase: the API accepts the same Firebase sign-in token and stores the profile in PostgreSQL.
class ApiConfig {
  const ApiConfig({this.baseUrl = '', this.areas = const {}});

  /// The build's own settings (`--dart-define`).
  factory ApiConfig.fromEnvironment() => ApiConfig.parse(
        const String.fromEnvironment('UNISTAY_API_URL'),
        const String.fromEnvironment('UNISTAY_API_AREAS'),
      );

  factory ApiConfig.parse(String url, String areas) => ApiConfig(
        baseUrl: url.trim().replaceFirst(RegExp(r'/+$'), ''),
        areas: areas.split(',').map((a) => a.trim().toLowerCase()).where((a) => a.isNotEmpty).toSet(),
      );

  static const off = ApiConfig();

  final String baseUrl;
  final Set<String> areas;

  /// Whether [area] is served by the API in this build.
  bool uses(String area) =>
      baseUrl.isNotEmpty &&
      areas.contains(area) &&
      // A boost and a plan's allowance act on listings, so billing moves only together with them.
      (area != billing || areas.contains(listings));

  /// The areas the API can serve today.
  static const listings = 'listings';
  static const bookings = 'bookings';
  static const reviews = 'reviews';
  static const chat = 'chat';
  static const favourites = 'favourites';
  static const support = 'support';
  static const billing = 'billing';
  static const verification = 'verification';
}
