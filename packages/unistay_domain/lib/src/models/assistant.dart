import 'inspection.dart';
import 'json_utils.dart';

/// A listing as the assistant shows it: only what a card needs.
class AssistantListing {
  const AssistantListing({
    required this.id,
    required this.title,
    required this.area,
    required this.university,
    required this.monthlyRent,
    this.rating = 0,
    this.reviewCount = 0,
    this.distanceKm,
    this.distanceFrom = '',
    this.photo = '',
    this.inspection,
  });

  final String id;
  final String title;
  final String area;
  final String university;
  final int monthlyRent;
  final double rating;
  final int reviewCount;
  final double? distanceKm;

  /// The campus [distanceKm] is measured from when the question named one; '' for the listing's own.
  final String distanceFrom;
  final String photo;

  /// The listing's inspection mark, with its day only.
  final Inspection? inspection;

  factory AssistantListing.fromMap(Map<String, dynamic> m) => AssistantListing(
        id: readString(m['id']),
        title: readString(m['title']),
        area: readString(m['area']),
        university: readString(m['university']),
        monthlyRent: readInt(m['monthlyRent']),
        rating: readDouble(m['rating']),
        reviewCount: readInt(m['reviewCount']),
        distanceKm: readDoubleOrNull(m['distanceKm']),
        distanceFrom: readString(m['distanceFrom']),
        photo: readString(m['photo']),
        inspection: Inspection.fromValue({'date': m['inspectedOn']}),
      );
}

/// One answer from the assistant.
class AssistantReply {
  const AssistantReply({required this.text, this.listings = const [], this.suggestions = const []});

  /// The longest message the server accepts.
  static const maxMessageLength = 300;

  final String text;
  final List<AssistantListing> listings;

  /// Messages the student can send with one tap.
  final List<String> suggestions;

  factory AssistantReply.fromMap(Map<String, dynamic> m) => AssistantReply(
        text: readString(m['text']),
        listings: [
          if (m['listings'] is List)
            for (final x in m['listings'] as List)
              if (x is Map) AssistantListing.fromMap(Map<String, dynamic>.from(x)),
        ],
        suggestions: readStringList(m['suggestions']),
      );
}
