import 'json_utils.dart';

class ReviewCategories {
  const ReviewCategories({
    required this.security,
    required this.cleanliness,
    required this.electricity,
    required this.water,
    required this.landlord,
    required this.value,
  });

  /// All categories set to the same score (used by the quick review form).
  const ReviewCategories.uniform(double s)
      : security = s,
        cleanliness = s,
        electricity = s,
        water = s,
        landlord = s,
        value = s;

  final double security;
  final double cleanliness;
  final double electricity;
  final double water;
  final double landlord;
  final double value;

  Map<String, double> asLabelledMap() => {
        'Security': security,
        'Cleanliness': cleanliness,
        'Electricity': electricity,
        'Water': water,
        'Landlord': landlord,
        'Value': value,
      };

  Map<String, dynamic> toMap() => {
        'security': security,
        'cleanliness': cleanliness,
        'electricity': electricity,
        'water': water,
        'landlord': landlord,
        'value': value,
      };

  factory ReviewCategories.fromMap(Map<String, dynamic> m) => ReviewCategories(
        security: readDouble(m['security']),
        cleanliness: readDouble(m['cleanliness']),
        electricity: readDouble(m['electricity']),
        water: readDouble(m['water']),
        landlord: readDouble(m['landlord']),
        value: readDouble(m['value']),
      );
}

class Review {
  const Review({
    required this.id,
    required this.propertyId,
    required this.userId,
    required this.userName,
    this.userAvatarUrl,
    required this.rating,
    required this.categories,
    required this.comment,
    required this.createdAt,
    this.verifiedStudent = false,
  });

  final String id;
  final String propertyId;
  final String userId;
  final String userName;
  final String? userAvatarUrl;
  final int rating;
  final ReviewCategories categories;
  final String comment;
  final int createdAt;

  /// Written with a verified university email (see `Catalog.isUniversityEmail`).
  final bool verifiedStudent;

  static const int maxCommentLength = 1000;

  /// One review per student per listing: the review doc id is derived from both ids.
  static String idFor(String propertyId, String userId) => '${propertyId}__$userId';

  /// The day the security rules count as today, as yyyymmdd: the Cairo date, taken two hours ahead
  /// of UTC (`cairoDay()` in firestore.rules).
  static int rulesDay(DateTime now) {
    final t = now.toUtc().add(const Duration(hours: 2));
    return t.year * 10000 + t.month * 100 + t.day;
  }

  /// Whether a stay from [fromDay] (yyyymmdd) has begun at [now], so that its student may review.
  static bool stayHasBegun(int fromDay, DateTime now) => fromDay <= rulesDay(now);

  /// Property average after adding a review. Stored unrounded.
  static double averageAfterAdding(double avg, int count, int stars) =>
      (avg * count + stars) / (count + 1);

  /// Property average after removing a review, clamped to 0..5. Zero when no reviews remain.
  static double averageAfterRemoving(double avg, int count, int stars) {
    if (count <= 1) return 0;
    return ((avg * count - stars) / (count - 1)).clamp(0.0, 5.0).toDouble();
  }

  Map<String, dynamic> toMap() => {
        'propertyId': propertyId,
        'userId': userId,
        'userName': userName,
        'userAvatarUrl': userAvatarUrl,
        'rating': rating,
        'categories': categories.toMap(),
        'comment': comment,
        'createdAt': createdAt,
        'verifiedStudent': verifiedStudent,
      };

  factory Review.fromMap(String id, Map<String, dynamic> m) => Review(
        id: id,
        propertyId: readString(m['propertyId']),
        userId: readString(m['userId']),
        userName: readString(m['userName'], 'Student'),
        userAvatarUrl: readStringOrNull(m['userAvatarUrl']),
        rating: readInt(m['rating'], 5),
        categories: m['categories'] is Map
            ? ReviewCategories.fromMap(Map<String, dynamic>.from(m['categories'] as Map))
            : const ReviewCategories.uniform(5),
        comment: readString(m['comment']),
        createdAt: readMillis(m['createdAt']),
        verifiedStudent: readBool(m['verifiedStudent']),
      );
}
