// What the student screens read from the server: the home feed that is reused for a while, the
// further candidates asked for only when the deck is thin, the price guide read once it is scrolled
// to, and the lists that are read a page at a time.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_mobile/screens/reviews_screen.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:student_mobile/widgets/listing_trust.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import 'fakes.dart';

const _msa = 'MSA University, October';
const _october = '6th of October University';

final _me = studentProfile.copyWith(university: _october, budget: 5000);

Property _p(String id, {String university = _october}) => Property.fromMap(id, {
      ...sampleListing(id: id, title: 'Flat $id', landlordId: 'landlord-$id').toMap(),
      'university': university,
    });

/// Counts what the feed asks for.
class _Repo extends FakePropertyRepository {
  _Repo({super.listings = const []});

  final asked = <String>[];

  @override
  Future<PropertyPage> search(FilterState filters, String text, {Object? cursor, int limit = 20}) {
    asked.add('search ${filters.sortBy.name} $limit');
    return super.search(filters, text, cursor: cursor, limit: limit);
  }

  @override
  Future<List<Property>> featured({int limit = 10}) {
    asked.add('featured');
    return super.featured(limit: limit);
  }

  @override
  Future<List<Property>> nearest({String? university, int limit = 10}) {
    asked.add('nearest');
    return super.nearest(university: university, limit: limit);
  }

  @override
  Future<List<Property>> candidates(
      {required String university, required int budget, CandidateSlice slice = CandidateSlice.nearBudget}) async {
    asked.add('candidates ${slice.name}');
    return const [];
  }

  @override
  Future<List<Property>> byIds(List<String> ids) {
    asked.add('byIds ${ids.join(',')}');
    return super.byIds(ids);
  }
}

class _LiveUsers extends FakeUserRepository {
  _LiveUsers() : super(profile: _me);
}

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 40));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final plenty = [for (var i = 0; i < 12; i++) _p('o$i'), _p('m1', university: _msa)];

  /// A signed-in session with a home feed over [repo], reading the time from [now].
  Future<({HomeFeedCubit feed, FakeAuthRepository auth, SessionCubit session})> start(
    _Repo repo, {
    DateTime Function()? now,
    LocalStore? local,
    UserProfile? me,
  }) async {
    final auth = FakeAuthRepository();
    final users = me == null ? _LiveUsers() : FakeUserRepository(profile: me);
    final session = SessionCubit(auth: auth, users: users, local: local);
    final feed = HomeFeedCubit(session: session, properties: repo, local: local, clock: now);
    addTearDown(() async {
      await feed.close();
      await session.close();
    });
    auth.emitUid(_me.id);
    await _settle();
    return (feed: feed, auth: auth, session: session);
  }

  test('one load asks four queries while enough listings suit the student', () async {
    final repo = _Repo(listings: plenty);
    await start(repo);

    expect(repo.asked, ['featured', 'nearest', 'search newest 10', 'candidates nearBudget']);
  });

  test('a thin deck asks for the further candidates, a slice at a time', () async {
    final repo = _Repo(listings: [_p('o1'), _p('o2')]);
    await start(repo);

    expect(repo.asked.skip(3),
        ['candidates nearBudget', 'candidates cheaper', 'candidates elsewhere']);
  });

  test('listings the student refused do not count as suiting them', () async {
    final local = LocalStore();
    await local.write(_me.id, LocalStore.notInterested, {
      'ids': ['o0', 'o1', 'o2', 'o3'],
    });
    final repo = _Repo(listings: plenty.take(12).toList());
    await start(repo, local: local);

    expect(repo.asked, contains('candidates cheaper'));
  });

  test('a university\'s own feed asks two pages and the candidates', () async {
    final repo = _Repo(listings: plenty);
    final app = await start(repo);
    repo.asked.clear();

    app.feed.choose(_october);
    await _settle();

    expect(repo.asked, ['search recommended 20', 'search distance 10', 'candidates nearBudget']);
  });

  test('a feed is shown again for half an hour, and read anew after it or when asked', () async {
    var now = DateTime(2026, 12, 1, 10);
    final repo = _Repo(listings: plenty);
    final app = await start(repo, now: () => now);
    app.feed.choose(_october);
    await _settle();
    final ids = [for (final p in app.feed.state.pool) p.id];
    repo.asked.clear();

    // Back to the first choice and to the second: nothing is read.
    app.feed.choose(Catalog.allUniversities);
    await _settle();
    now = now.add(const Duration(minutes: 29));
    app.feed.choose(_october);
    await _settle();
    expect(repo.asked, isEmpty);
    expect([for (final p in app.feed.state.pool) p.id], ids);
    expect(app.feed.state.loading, isFalse);

    // Pull to refresh reads.
    await app.feed.load();
    expect(repo.asked, isNotEmpty);
    repo.asked.clear();

    now = now.add(const Duration(minutes: 30));
    app.feed.choose(Catalog.allUniversities);
    await _settle();
    expect(repo.asked, contains('featured'));
  });

  test('the feed outlasts the app being closed, for the same account only, and not a sign out', () async {
    var now = DateTime(2026, 12, 1, 10);
    final local = LocalStore();
    final repo = _Repo(listings: [
      ...plenty,
      _p('hidden').copyWith(landlordVerified: true),
    ]);
    final first = await start(repo, local: local, now: () => now);
    final ids = {for (final p in first.feed.state.pool) p.id};

    now = now.add(const Duration(minutes: 5));
    repo.asked.clear();
    final again = await start(repo, local: local, now: () => now);
    expect(repo.asked, isEmpty);
    expect({for (final p in again.feed.state.pool) p.id}, ids);
    // What only the server writes is kept too.
    expect(again.feed.state.pool.firstWhere((p) => p.id == 'hidden').landlordVerified, isTrue);

    again.auth.emitUid(null);
    await _settle();
    repo.asked.clear();
    await start(repo, local: local, now: () => now);
    expect(repo.asked, contains('featured'));
  });

  test('another budget is another feed', () async {
    final local = LocalStore();
    final repo = _Repo(listings: plenty);
    await start(repo, local: local);
    repo.asked.clear();

    await start(repo, local: local, me: _me.copyWith(budget: 6000));

    expect(repo.asked, contains('featured'));
  });

  testWidgets('the price guide reads nothing until its place is scrolled into view', (tester) async {
    final repo = _Compared();
    final services = buildServices(properties: repo);
    await tester.pumpWidget(RepositoryProvider<UniStayServices>.value(
      value: services,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(children: [
              Container(height: 2000, color: Colors.white),
              PriceGuideCard(property: sampleListing()),
              Container(height: 500, color: Colors.white),
            ]),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(repo.reads, 0);

    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -1700));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 100));
    await tester.pumpAndSettle();

    expect(repo.reads, 1);
  });

  testWidgets('reviews are read 30 at a time, with the stars of all of them counted by the server', (tester) async {
    tester.view.physicalSize = const Size(500, 12000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final reviews = _Reviews(45);
    final auth = FakeAuthRepository();
    final session = SessionCubit(auth: auth, users: _LiveUsers());
    final services = buildServices(auth: auth, properties: _Repo(listings: [sampleListing()]), reviews: reviews);
    addTearDown(session.close);
    auth.emitUid(_me.id);
    await tester.pumpWidget(RepositoryProvider<UniStayServices>.value(
      value: services,
      child: BlocProvider<SessionCubit>.value(
        value: session,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: AppTheme.light,
          home: const ReviewsScreen(propertyId: 'listing-1'),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final l = lookupAppLocalizations(const Locale('en'));

    expect(reviews.limits, [30]);
    expect(reviews.counted, 1);
    expect(find.text(l.reviewsFromNewest(30)), findsOneWidget);
    // The student's own review, older than those loaded, is read by its id.
    expect(reviews.found, [Review.idFor('listing-1', _me.id)]);

    await tester.tap(find.text(l.commonLoadMore));
    await tester.pumpAndSettle();

    expect(reviews.limits, [30, 60]);
    expect(reviews.counted, 1);
    expect(find.text(l.commonLoadMore), findsNothing);
    expect(find.text(l.reviewsFromNewest(30)), findsNothing);
  });

  test('the student\'s requests are read a page at a time', () async {
    final bookings = _Paged();
    final auth = FakeAuthRepository();
    final session = SessionCubit(auth: auth, users: _LiveUsers());
    final cubit = StudentBookingsCubit(session: session, bookings: bookings);
    addTearDown(() async {
      await cubit.close();
      await session.close();
    });
    auth.emitUid(_me.id);
    await _settle();

    expect(bookings.limits, [PageSizes.bookings]);
  });
}

class _Compared extends FakePropertyRepository {
  int reads = 0;

  @override
  Future<List<Property>> comparable(Property listing) async {
    reads++;
    return const [];
  }
}

class _Reviews extends FakeReviewRepository {
  _Reviews(this.total) : super(eligible: false);

  final int total;
  final limits = <int>[];
  final found = <String>[];
  int counted = 0;

  @override
  Stream<List<Review>> watchForProperty(String propertyId, {int limit = 0}) {
    limits.add(limit);
    return Stream.value([
      for (var i = 0; i < total && i < limit; i++)
        Review.fromMap('r$i', {'propertyId': propertyId, 'userId': 'u$i', 'userName': 'U', 'rating': 4, 'createdAt': i}),
    ]);
  }

  @override
  Future<Map<int, int>> starCounts(String propertyId) async {
    counted++;
    return {4: total};
  }

  @override
  Future<Review?> find(String reviewId) async {
    found.add(reviewId);
    return null;
  }
}

class _Paged implements BookingRepository {
  final limits = <int>[];

  @override
  Stream<List<Booking>> watchForStudent(String studentId, {required int limit}) {
    limits.add(limit);
    return Stream.value(const []);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
