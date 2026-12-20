/// Enumerations shared across the UniStay domain.
///
/// Every enum that is stored in Firestore has a stable `value` string and a
/// `fromValue` parser so documents stay readable and forward compatible.
library;

enum UserRole {
  student('student'),
  landlord('landlord');

  const UserRole(this.value);
  final String value;

  static UserRole fromValue(String? v) =>
      UserRole.values.firstWhere((e) => e.value == v, orElse: () => UserRole.student);
}

enum PropertyType {
  apartment('Apartment'),
  privateRoom('Private Room'),
  sharedRoom('Shared Room'),
  bed('Bed');

  const PropertyType(this.label);
  final String label;

  static PropertyType fromLabel(String? v) => PropertyType.values
      .firstWhere((e) => e.label == v, orElse: () => PropertyType.privateRoom);
}

enum GenderPref {
  any('Any'),
  male('Male'),
  female('Female');

  const GenderPref(this.label);
  final String label;

  static GenderPref fromLabel(String? v) =>
      GenderPref.values.firstWhere((e) => e.label == v, orElse: () => GenderPref.any);
}

enum AvailabilityStatus {
  available('Available'),
  fewLeft('Few spaces left'),
  fullyBooked('Fully Booked');

  const AvailabilityStatus(this.label);
  final String label;

  static AvailabilityStatus fromLabel(String? v) => AvailabilityStatus.values
      .firstWhere((e) => e.label == v, orElse: () => AvailabilityStatus.available);
}

enum BookingKind {
  booking('booking'),
  visit('visit');

  const BookingKind(this.value);
  final String value;

  static BookingKind fromValue(String? v) =>
      BookingKind.values.firstWhere((e) => e.value == v, orElse: () => BookingKind.visit);
}

enum BookingStatus {
  pending('Pending'),
  accepted('Accepted'),
  rejected('Rejected'),
  cancelled('Cancelled');

  const BookingStatus(this.label);
  final String label;

  bool get isActive => this == pending || this == accepted;

  static BookingStatus fromLabel(String? v) => BookingStatus.values
      .firstWhere((e) => e.label == v, orElse: () => BookingStatus.pending);
}

enum NotificationType {
  booking('booking'),
  message('message'),
  match('match'),
  price('price'),
  availability('availability'),
  visit('visit');

  const NotificationType(this.value);
  final String value;

  static NotificationType fromValue(String? v) => NotificationType.values
      .firstWhere((e) => e.value == v, orElse: () => NotificationType.booking);
}

enum NearbyServiceType {
  transport('transport'),
  supermarket('supermarket'),
  pharmacy('pharmacy'),
  hospital('hospital'),
  restaurant('restaurant'),
  cafe('cafe'),
  bank('bank'),
  mosque('mosque'),
  gym('gym'),
  laundry('laundry'),
  other('other');

  const NearbyServiceType(this.value);
  final String value;

  static NearbyServiceType fromValue(String? v) => NearbyServiceType.values
      .firstWhere((e) => e.value == v, orElse: () => NearbyServiceType.transport);
}

enum SortBy {
  recommended('recommended', 'Sort: Recommended'),
  priceAsc('price_asc', 'Price: Low to High'),
  priceDesc('price_desc', 'Price: High to Low'),
  distance('distance', 'Distance: Nearest'),
  rating('rating', 'Rating: Highest'),
  newest('newest', 'Newest First');

  const SortBy(this.value, this.label);
  final String value;
  final String label;
}

enum FurnishedFilter {
  any('Any'),
  furnished('Furnished'),
  unfurnished('Unfurnished');

  const FurnishedFilter(this.label);
  final String label;
}
