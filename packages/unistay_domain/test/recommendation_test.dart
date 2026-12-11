import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

Property _p(
  String id, {
  int rent = 3000,
  PropertyType type = PropertyType.apartment,
  String area = 'Dokki',
  String uni = 'Cairo University, Giza',
  List<String> amenities = const ['Wi-Fi'],
  double rating = 4,
  int reviews = 5,
  String? landlord,
}) =>
    Property(
      id: id,
      title: 'Prop $id',
      address: 'Street $id',
      area: area,
      university: uni,
      distanceKm: 1,
      monthlyRent: rent,
      deposit: rent,
      additionalCosts: '',
      type: type,
      gender: GenderPref.any,
      furnished: true,
      rooms: 2,
      availableBeds: 1,
      availability: AvailabilityStatus.available,
      featured: false,
      rating: rating,
      reviewCount: reviews,
      views: 0,
      favoritesCount: 0,
      description: '',
      rules: const [],
      amenities: amenities,
      photos: const [],
      landlordId: landlord ?? 'l-$id',
      landlordName: 'L',
      landlordPhone: '',
      nearbyServices: const [],
      createdAt: 0,
    );

UserProfile _user({
  List<String> favorites = const [],
  List<String> viewed = const [],
  List<String> searches = const [],
}) =>
    UserProfile(
      id: 'u',
      name: 'S',
      email: 's@cu.edu.eg',
      role: UserRole.student,
      university: 'Cairo University, Giza',
      budget: 5000,
      favorites: favorites,
      recentlyViewed: viewed,
      recentSearches: searches,
    );

List<String> _ids(List<AIRecommendation> recs) => [for (final r in recs) r.propertyId];

void main() {
  // Two kinds of listing that are otherwise equal for a student with no history.
  final room = _p('room', type: PropertyType.sharedRoom, area: 'Dokki', rent: 2500);
  final flat = _p('flat', type: PropertyType.apartment, area: 'Maadi', rent: 4800);

  test('views shift the ranking towards similar listings', () {
    final seen = _p('seen', type: PropertyType.apartment, area: 'Maadi', rent: 4700);
    final recs = computeRecommendations(_user(viewed: ['seen']), [room, flat], history: [seen]);
    expect(_ids(recs).first, 'flat');
    expect(recs.first.reasons.map((r) => r.kind), contains(RecommendationReasonKind.similarViewed));

    final cheap = _p('cheap', type: PropertyType.sharedRoom, area: 'Dokki', rent: 2400);
    final other = computeRecommendations(_user(viewed: ['cheap']), [room, flat], history: [cheap]);
    expect(_ids(other).first, 'room');
  });

  test('a saved listing counts for more than a viewed one', () {
    final liked = _p('liked', type: PropertyType.sharedRoom, area: 'Dokki', rent: 2500);
    final glanced = _p('glanced', type: PropertyType.apartment, area: 'Maadi', rent: 4800);
    final recs = computeRecommendations(
      _user(favorites: ['liked'], viewed: ['glanced']),
      [flat, room],
      history: [liked, glanced],
    );
    expect(_ids(recs).first, 'room');
    expect(recs.first.reasons.map((r) => r.kind), contains(RecommendationReasonKind.similarSaved));
  });

  test('a booking request is the strongest signal', () {
    final saved = _p('saved', type: PropertyType.sharedRoom, area: 'Dokki', rent: 2500);
    final booked = _p('booked', type: PropertyType.apartment, area: 'Maadi', rent: 4800);
    final recs = computeRecommendations(
      _user(favorites: ['saved']),
      [room, flat],
      history: [saved, booked],
      requested: {'booked'},
    );
    expect(_ids(recs).first, 'flat');
  });

  test('a recent search raises matching listings, and the newest search counts most', () {
    final recs = computeRecommendations(_user(searches: ['maadi', 'dokki']), [room, flat]);
    expect(_ids(recs).first, 'flat');
    expect(recs.first.reasons.first.kind, RecommendationReasonKind.recentSearch);
    expect(searchMatch(flat, ['near the maadi']), 1);
    expect(searchMatch(room, ['maadi']), 0);
  });

  test('listings already saved or requested come after new ones', () {
    final recs = computeRecommendations(_user(favorites: ['room']), [room, flat], requested: const {});
    expect(_ids(recs), ['flat', 'room']);
    expect(_ids(computeRecommendations(_user(favorites: ['room']), [room])), ['room']);
  });

  test('the list is varied across landlords', () {
    final recs = computeRecommendations(
      _user(),
      [
        _p('a', landlord: 'one', area: 'A', rating: 4.9),
        _p('b', landlord: 'one', area: 'B', rating: 4.8),
        _p('c', landlord: 'two', area: 'C', rating: 4.4),
      ],
      limit: 2,
    );
    expect(_ids(recs), ['a', 'c']);
  });

  test('a poor fit scores low instead of being shown as a strong match', () {
    final recs = computeRecommendations(_user(), [_p('far', rent: 12000, uni: 'Ain Shams University')]);
    expect(recs.single.matchScore, lessThan(40));
  });

  test('one five-star review does not beat many good ones', () {
    final recs = computeRecommendations(_user(), [
      _p('single', rating: 5, reviews: 1),
      _p('many', rating: 4.8, reviews: 60),
    ]);
    expect(_ids(recs).first, 'many');
  });

  test('at most three reasons are given, in display order', () {
    final recs = computeRecommendations(
      _user().copyWith(preferredType: PropertyType.sharedRoom),
      [room],
    );
    // The listing is also within 1 km of the campus: a fourth reason, which is left out.
    expect(recs.single.reasons.map((r) => r.kind), [
      RecommendationReasonKind.budget,
      RecommendationReasonKind.nearUniversity,
      RecommendationReasonKind.preferredType,
    ]);
  });

  test('no history means no taste', () {
    expect(learnTaste(interestWeights(_user(), const {}), [room, flat]).isEmpty, isTrue);
    final taste = learnTaste(interestWeights(_user(favorites: ['room']), const {}), [room, flat]);
    expect(taste.types, {PropertyType.sharedRoom: 1});
    expect(taste.rent, 2500);
  });
}
