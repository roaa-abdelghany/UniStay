import 'property.dart';

/// One page of server search results.
class PropertyPage {
  const PropertyPage({required this.items, required this.hasMore, this.cursor});

  /// Matches that passed the client-side filters, in server order.
  final List<Property> items;

  /// Opaque position to pass back as `cursor` for the next page; `null` when there is none.
  final Object? cursor;

  /// True when the server has more documents after [cursor].
  final bool hasMore;
}
