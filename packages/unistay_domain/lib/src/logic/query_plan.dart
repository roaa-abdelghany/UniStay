import '../catalog.dart';
import '../enums.dart';
import '../models/filter_state.dart';
import 'text_tokens.dart';

/// One server-side ordering key: a `properties` field and its direction.
typedef QueryOrder = ({String field, bool descending});

/// The part of a search the server can answer with an index. Everything else is applied
/// on the client by `queryProperties`.
class ServerQueryPlan {
  const ServerQueryPlan({
    required this.orderBy,
    this.university,
    this.type,
    this.keywords = const [],
    this.minRent,
    this.maxRent,
  });

  /// Equality on `university`; `null` for "All Universities".
  final String? university;

  /// Equality on the stored type label; `null` for any type.
  final PropertyType? type;

  /// Spellings of one search word, of which the listing's `keywords` must hold any
  /// (`array-contains`, or `array-contains-any` for more than one). The first is the one
  /// `Property.keywords` stores now; the others find listings saved with the word as typed.
  /// Empty when the search has no word.
  final List<String> keywords;

  String? get keyword => keywords.isEmpty ? null : keywords.first;

  /// Lower bound on `monthlyRent`, only set when sorting by price.
  final int? minRent;

  /// Upper bound on `monthlyRent`, only set when sorting by price and below the slider maximum.
  final int? maxRent;

  /// Ordering keys, most significant first. Equal keys keep the server order.
  final List<QueryOrder> orderBy;
}

/// Stored prefixes stop here.
const int _maxKeywordLength = 10;

final RegExp _arabicLetter = RegExp(r'[\u0621-\u064A]');

/// The longest word is the most selective, so its spellings are the ones sent to the server.
List<String> _keywordsToAsk(String search) {
  final terms = searchTerms(search);
  if (terms.isEmpty) return const [];
  var word = terms.first;
  for (final t in terms) {
    if (t.raw.length > word.raw.length) word = t;
  }
  final spellings = [
    word.stem,
    word.raw,
    word.folded,
    if (_arabicLetter.hasMatch(word.raw)) ...[
      // Listings saved without folding hold the word with the article, or without it.
      if (!word.stem.startsWith(arabicArticle)) '$arabicArticle${word.stem}',
      if (!word.raw.startsWith(arabicArticle)) '$arabicArticle${word.raw}',
      stripArticle(word.raw),
    ],
  ];
  return {
    for (final s in spellings) String.fromCharCodes(s.runes.take(_maxKeywordLength)),
  }.toList();
}

/// A search the server's orders cannot answer: distances are measured from a chosen `campus`, for
/// listings of other universities too, and they limit the results (to `maxKm`) or order them. The
/// listings around the campus are then read by their position.
typedef AroundPlan = ({String campus, double? maxKm});

/// How to read [f] around a campus, or null when the query of [planQuery] answers it.
AroundPlan? planAround(FilterState f) {
  final campus = f.distanceFrom;
  // Listings of the campus's own university store their distance from it: the server can order those.
  if (campus == null || campus == f.university || Catalog.locationOf(campus) == null) return null;
  final limit = f.distanceLimitKm;
  if (limit == null && f.sortBy != SortBy.distance) return null;
  return (campus: campus, maxKm: limit);
}

/// Pure translation of the filters and search text into a server query.
ServerQueryPlan planQuery(FilterState f, String search) {
  final isPriceSort = f.sortBy == SortBy.priceAsc || f.sortBy == SortBy.priceDesc;
  final List<QueryOrder> order = switch (f.sortBy) {
    SortBy.recommended => const [
        (field: 'featured', descending: true),
        (field: 'createdAt', descending: true),
      ],
    SortBy.priceAsc => const [(field: 'monthlyRent', descending: false)],
    SortBy.priceDesc => const [(field: 'monthlyRent', descending: true)],
    SortBy.distance => const [(field: 'distanceKm', descending: false)],
    SortBy.rating => const [(field: 'rating', descending: true)],
    SortBy.newest => const [(field: 'createdAt', descending: true)],
  };

  return ServerQueryPlan(
    university: f.university == Catalog.allUniversities ? null : f.university,
    type: f.type,
    keywords: _keywordsToAsk(search),
    orderBy: order,
    minRent: isPriceSort && f.minRent > 0 ? f.minRent : null,
    maxRent: isPriceSort && f.maxRent < FilterState.rentSliderMax ? f.maxRent : null,
  );
}
