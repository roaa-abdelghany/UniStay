import '../models/property.dart';

/// Which listings a price guide compares with: those of the same type in the listing's area, or, when
/// there are too few, those of the same type listed for its university.
enum PriceScope { area, university }

/// How a listing's rent compares with that of similar listings.
class PriceGuide {
  const PriceGuide({required this.scope, required this.count, required this.typicalRent, required this.percent});

  /// The fewest comparable listings a guide is shown with.
  static const minimumListings = 5;

  /// The most listings read for each way of being comparable (see `PropertyRepository.comparable`).
  static const readLimit = 30;

  /// A difference of at most this many percent counts as typical.
  static const typicalWithin = 5;

  final PriceScope scope;

  /// How many other listings were compared.
  final int count;

  /// Their middle rent.
  final int typicalRent;

  /// How far the listing's rent is from [typicalRent], in whole percent; negative when below.
  final int percent;

  bool get isTypical => percent.abs() <= typicalWithin;

  /// The guide for [listing] from [others], or null when fewer than [minimumListings] of them are
  /// comparable. The listing itself, hidden listings and rents of 0 do not count, nor does one
  /// listing twice.
  static PriceGuide? of(Property listing, Iterable<Property> others) {
    if (listing.monthlyRent <= 0) return null;
    final seen = <String>{listing.id};
    final similar = [
      for (final o in others)
        if (o.type == listing.type && !o.hiddenFromStudents && o.monthlyRent > 0 && seen.add(o.id)) o,
    ];
    String fold(String area) => area.trim().toLowerCase();
    final area = fold(listing.area);
    for (final (scope, group) in [
      (PriceScope.area, similar.where((o) => area.isNotEmpty && fold(o.area) == area)),
      (PriceScope.university, similar.where((o) => o.university == listing.university)),
    ]) {
      final rents = [for (final o in group) o.monthlyRent]..sort();
      if (rents.length < minimumListings) continue;
      final middle = rents.length ~/ 2;
      final typical = rents.length.isOdd ? rents[middle] : ((rents[middle - 1] + rents[middle]) / 2).round();
      return PriceGuide(
        scope: scope,
        count: rents.length,
        typicalRent: typical,
        percent: ((listing.monthlyRent - typical) * 100 / typical).round(),
      );
    }
    return null;
  }
}
