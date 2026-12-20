import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import 'learning_cubit.dart';

/// The campus distances are shown from for [me]; null when the profile names none that is listed.
String? campusOf(UserProfile? me) =>
    me != null && Catalog.selectableUniversities.contains(me.university) ? me.university : null;

/// Home: featured listings, the nearest to the campus, and the candidates the recommendations are
/// scored from. Loaded from the server, never from the whole listing.
class HomeFeed {
  const HomeFeed({
    this.featured = const [],
    this.nearest = const [],
    this.candidates = const [],
    this.history = const [],
    this.loading = false,
    this.failed = false,
    this.university = Catalog.allUniversities,
  });

  /// The university chosen on the home screen when these were asked for: all of them are listed for
  /// it. [Catalog.allUniversities]: they are of every university, the nearest being to the
  /// student's own campus.
  final String university;

  final List<Property> featured;
  final List<Property> nearest;
  final List<Property> candidates;

  /// Listings the student viewed, saved or asked about, for learning what they like.
  final List<Property> history;

  /// Everything that can be recommended: each loaded listing once.
  List<Property> get pool {
    final seen = <String>{};
    return [
      for (final p in [...candidates, ...nearest, ...featured])
        if (seen.add(p.id)) p,
    ];
  }
  final bool loading;
  final bool failed;

  bool get isEmpty => featured.isEmpty && nearest.isEmpty && candidates.isEmpty;

  HomeFeed _withLoading(bool loading, {bool failed = false}) =>
      HomeFeed(
          featured: featured,
          nearest: nearest,
          candidates: candidates,
          history: history,
          loading: loading,
          failed: failed,
          university: university);

  HomeFeed _withHistory(List<Property> history) => HomeFeed(
      featured: featured,
      nearest: nearest,
      candidates: candidates,
      history: history,
      loading: loading,
      failed: failed,
      university: university);
}

/// A [HomeFeed] that follows the university chosen in [search], the one Search, Map and Filters use.
///
/// A feed that was loaded is shown again, without reading it anew, for [reuseFor] for the same
/// account, university and budget, also after the app was closed (with [local]). [load] always reads
/// anew. Listings blocked, hidden or refused are filtered out where they are shown, and opening a
/// listing reads it as it is now.
class HomeFeedCubit extends Cubit<HomeFeed> {
  HomeFeedCubit({
    required SessionCubit session,
    required PropertyRepository properties,
    SearchCubit? search,
    LocalStore? local,
    bool Function(Property listing)? leftOut,
    DateTime Function()? clock,
  })  : _properties = properties,
        _local = local,
        _leftOut = leftOut,
        _clock = clock ?? DateTime.now,
        _university = search?.state.filters.university ?? Catalog.allUniversities,
        super(HomeFeed(loading: true, university: search?.state.filters.university ?? Catalog.allUniversities)) {
    _searchSub = search?.stream.listen((s) => choose(s.filters.university));
    _sessionSub = session.stream.listen(_onSession);
    _onSession(session.state);
  }

  /// How long a loaded feed is shown again.
  static const reuseFor = Duration(minutes: 30);

  /// With at least this many listings that suit the student, no more are read to recommend from.
  static const enoughForDeck = 10;

  /// How many feeds are remembered on the device, the latest.
  static const _keptOnDevice = 3;

  final PropertyRepository _properties;
  final LocalStore? _local;

  /// Listings that are not recommended for a reason the feed cannot know itself (a block).
  final bool Function(Property listing)? _leftOut;
  final DateTime Function() _clock;
  StreamSubscription<SessionState>? _sessionSub;
  StreamSubscription<SearchState>? _searchSub;
  String _university;
  String? _campus;

  /// The budget the candidates were asked for.
  int _budget = UserProfile.noBudget;

  /// Ids of the listings the student saved or viewed.
  List<String> _touched = const [];

  UserProfile? _me;

  /// The feeds loaded for the account signed in, by what they were asked for.
  final _kept = <String, _KeptFeed>{};

  /// What the feed now shown was asked for.
  String? _shown;

  int _generation = 0;

  void _onSession(SessionState s) {
    final profile = s.profile;
    if (profile?.id != _me?.id) {
      _kept.clear();
      _shown = null;
      // Another account's feed is read for it, even for the same campus and budget.
      _campus = null;
    }
    _me = profile;
    if (profile == null) {
      _touched = const [];
      _generation++;
      // Still resolving the session is not the same as signed out: keep showing the loader.
      if (!isClosed) {
        emit(HomeFeed(loading: s.status != SessionStatus.unauthenticated, university: _university));
      }
      return;
    }
    final touched = <String>{...profile.favorites, ...profile.recentlyViewed}.toList();
    final changed = !listEquals(touched, _touched);
    _touched = touched;
    // The queries depend only on the campus and the budget.
    if (profile.university == _campus && profile.budget == _budget) {
      if (changed) unawaited(_loadHistory(_generation));
      return;
    }
    _campus = profile.university;
    _budget = profile.budget;
    unawaited(_load(reuse: true));
  }

  /// Fetches the listings the student touched that are not loaded yet. With [refresh], those
  /// fetched earlier are fetched again, and one that no longer exists is dropped. Recommendations
  /// work without them, so a failure is ignored.
  Future<void> _loadHistory(int gen, {bool refresh = false}) async {
    final have = {for (final p in [...state.pool, if (!refresh) ...state.history]) p.id};
    final missing = [
      for (final id in _touched)
        if (!have.contains(id)) id,
    ];
    if (missing.isEmpty) return;
    try {
      final found = await _properties.byIds(missing);
      if (isClosed || gen != _generation) return;
      final asked = missing.toSet();
      if (found.isEmpty && !state.history.any((p) => asked.contains(p.id))) return;
      emit(state._withHistory(_union([...found, ...state.history.where((p) => !asked.contains(p.id))])));
      final kept = _kept[_shown];
      if (kept != null) {
        _kept[_shown!] = kept.withHistory(state.history);
        _keep();
      }
    } catch (_) {
      // Keep what is already loaded.
    }
  }

  /// Loads the feed again for [university], the one now chosen. Nothing of the choice before is
  /// shown meanwhile, and answers to it that are still on their way are ignored.
  void choose(String university) {
    if (isClosed || university == _university) return;
    _university = university;
    // Nobody signed in: nothing is read.
    if (_campus == null) {
      emit(HomeFeed(loading: state.loading, university: university));
      return;
    }
    emit(HomeFeed(history: state.history, loading: true, university: university));
    unawaited(_load(reuse: true));
  }

  /// Reads the feed anew. Pull-to-refresh awaits it; responses to an older load are ignored.
  Future<void> load() => _load(reuse: false);

  /// Loads the feed; with [reuse], one loaded a short while ago is shown instead of reading it.
  Future<void> _load({required bool reuse}) async {
    final gen = ++_generation;
    final uid = _me?.id;
    final campus = _campus ?? Catalog.defaultUniversity;
    final budget = _budget;
    final university = _university;
    final key = '$university|$campus|$budget';
    if (!isClosed) emit(state._withLoading(true));
    try {
      final good = _suits(university, budget, await _refused(uid));
      if (isClosed || gen != _generation) return;
      if (reuse && uid != null) {
        if (!_kept.containsKey(key)) await _restore(uid);
        if (isClosed || gen != _generation) return;
        final kept = _kept[key];
        if (kept != null && _stillServes(kept, good)) {
          _shown = key;
          emit(HomeFeed(
            featured: kept.featured,
            nearest: kept.nearest,
            candidates: kept.candidates,
            history: _union([...state.history, ...kept.history]),
            university: university,
          ));
          await _loadHistory(gen);
          return;
        }
      }
      final found = university == Catalog.allUniversities
          ? await _everywhere(campus, budget, good)
          : await _listedFor(university, budget, good);
      if (isClosed || gen != _generation) return;
      emit(HomeFeed(
        featured: found.featured,
        nearest: found.nearest,
        candidates: found.candidates,
        history: state.history,
        university: university,
      ));
      _shown = key;
      _kept.remove(key);
      // A feed that is empty or missing a part is read again next time.
      if (!found.failed && !state.isEmpty) {
        _kept[key] = _KeptFeed(
          at: _clock(),
          complete: found.complete,
          featured: found.featured,
          nearest: found.nearest,
          candidates: found.candidates,
          history: state.history,
        );
        _keep();
      }
      await _loadHistory(gen, refresh: true);
    } catch (_) {
      if (isClosed || gen != _generation) return;
      emit(state._withLoading(false, failed: true));
    }
  }

  /// Whether [kept] may be shown instead of reading the feed: it is recent, and either all there was
  /// to read was read or enough of it still suits the student.
  bool _stillServes(_KeptFeed kept, bool Function(Property) good) {
    final age = _clock().difference(kept.at);
    if (age.isNegative || age >= reuseFor) return false;
    return kept.complete ||
        _union([...kept.candidates, ...kept.nearest, ...kept.featured]).where(good).length >= enoughForDeck;
  }

  /// The listings the student marked "Not interested" on this device.
  Future<Set<String>> _refused(String? uid) async {
    final saved = uid == null ? null : (await _local?.read(uid, LocalStore.notInterested))?['ids'];
    return {if (saved is List) ...saved.whereType<String>()};
  }

  /// Whether a listing is worth a place among the recommendations.
  bool Function(Property) _suits(String university, int budget, Set<String> refused) {
    final gender = _me?.preferredGender ?? GenderPref.any;
    final saved = {...?_me?.favorites};
    return (p) =>
        !p.hiddenFromStudents &&
        (university == Catalog.allUniversities || p.university == university) &&
        p.availability != AvailabilityStatus.fullyBooked &&
        (gender == GenderPref.any || p.gender == GenderPref.any || p.gender == gender) &&
        (budget <= 0 || p.monthlyRent <= budget) &&
        !saved.contains(p.id) &&
        !refused.contains(p.id) &&
        !(_leftOut?.call(p) ?? false);
  }

  /// The feed of every university, the nearest being to [campus].
  Future<_Listings> _everywhere(String campus, int budget, bool Function(Property) good) async {
    final base = await Future.wait<List<Property>>([
      _properties.featured(),
      _properties.nearest(university: campus),
      // New listings, which the recommendations keep places for.
      _properties
          .search(FilterState.defaults.copyWith(sortBy: SortBy.newest), '', limit: enoughForDeck)
          .then((page) => page.items),
    ]);
    final more = await _more(campus, budget, [for (final part in base) ...part], good, elsewhere: true);
    return (
      featured: base[0],
      nearest: base[1],
      candidates: _union([...base[2], ...more.found]),
      complete: more.complete,
      failed: more.failed,
    );
  }

  /// The feed of the listings listed for [university], asked for as Search asks for them.
  Future<_Listings> _listedFor(String university, int budget, bool Function(Property) good) async {
    final its = FilterState.defaults.copyWith(university: university);
    final pages = await Future.wait([
      // The usual order puts the featured ones first, then the newest, so its first page holds both.
      _properties.search(its, ''),
      _properties.search(its.copyWith(sortBy: SortBy.distance), '', limit: 10),
    ]);
    final usual = pages[0].items;
    final closest = pages[1].items;
    final more = await _more(university, budget, [...usual, ...closest], good, elsewhere: false);
    List<Property> only(Iterable<Property> found) => [
          for (final p in found)
            if (p.university == university && !p.hiddenFromStudents) p,
        ];
    return (
      featured: only(usual).where((p) => p.featured).take(10).toList(),
      nearest: only(closest).take(10).toList(),
      candidates: only(_union([...usual, ...more.found])),
      complete: more.complete,
      failed: more.failed,
    );
  }

  /// More to recommend from, beyond [have]: first what is near the budget, then further slices only
  /// while fewer than [enoughForDeck] listings suit the student. The feed works without them.
  /// `complete` says that every slice was read.
  Future<({List<Property> found, bool complete, bool failed})> _more(
      String campus, int budget, List<Property> have, bool Function(Property) good,
      {required bool elsewhere}) async {
    final slices = [
      CandidateSlice.nearBudget,
      if (budget > 0) CandidateSlice.cheaper,
      if (budget > 0 && elsewhere) CandidateSlice.elsewhere,
    ];
    final found = <Property>[];
    for (final slice in slices) {
      if (slice != slices.first && _union([...have, ...found]).where(good).length >= enoughForDeck) {
        return (found: found, complete: false, failed: false);
      }
      try {
        found.addAll(await _properties.candidates(university: campus, budget: budget, slice: slice));
      } catch (_) {
        return (found: found, complete: false, failed: true);
      }
    }
    return (found: found, complete: true, failed: false);
  }

  /// Saves the latest feeds on the device, each listing once.
  void _keep() {
    final uid = _me?.id;
    final local = _local;
    if (uid == null || local == null) return;
    final latest = (_kept.entries.toList()..sort((a, b) => b.value.at.compareTo(a.value.at))).take(_keptOnDevice);
    final listings = <String, Object?>{};
    List<String> ids(List<Property> found) {
      for (final p in found) {
        listings[p.id] ??= _stored(p);
      }
      return [for (final p in found) p.id];
    }

    final feeds = {
      for (final MapEntry(:key, :value) in latest)
        key: {
          'at': value.at.millisecondsSinceEpoch,
          'complete': value.complete,
          'featured': ids(value.featured),
          'nearest': ids(value.nearest),
          'candidates': ids(value.candidates),
          'history': ids(value.history),
        },
    };
    unawaited(local.write(uid, LocalStore.homeFeed, {'feeds': feeds, 'listings': listings}));
  }

  /// A listing as it is kept on the device: with what the server alone writes, and without the search
  /// keywords, which are built from the rest.
  static Map<String, Object?> _stored(Property p) => {
        ...p.toMap()..remove('keywords'),
        'hidden': p.hidden,
        'landlordVerified': p.landlordVerified,
        'requestsCount': p.requestsCount,
        if (p.inspection case final mark?) 'inspection': mark.toMap(),
      };

  /// Takes in the feeds saved on the device for [uid]. What cannot be read is left out.
  Future<void> _restore(String uid) async {
    final saved = await _local?.read(uid, LocalStore.homeFeed);
    if (saved == null || uid != _me?.id) return;
    try {
      final listings = saved['listings'] as Map<String, dynamic>;
      List<Property> of(Object? ids) => [
            for (final id in (ids as List).cast<String>())
              Property.fromMap(id, listings[id] as Map<String, dynamic>),
          ];
      for (final MapEntry(:key, :value) in (saved['feeds'] as Map<String, dynamic>).entries) {
        final feed = value as Map<String, dynamic>;
        _kept.putIfAbsent(
          key,
          () => _KeptFeed(
            at: DateTime.fromMillisecondsSinceEpoch(feed['at'] as int),
            complete: feed['complete'] == true,
            featured: of(feed['featured']),
            nearest: of(feed['nearest']),
            candidates: of(feed['candidates']),
            history: of(feed['history']),
          ),
        );
      }
    } catch (_) {
      // Saved by another version of the app, or damaged: read anew.
    }
  }

  static List<Property> _union(List<Property> all) {
    final seen = <String>{};
    return [
      for (final p in all)
        if (seen.add(p.id)) p,
    ];
  }

  @override
  Future<void> close() {
    _sessionSub?.cancel();
    _searchSub?.cancel();
    return super.close();
  }
}

/// What one load of the home screen found: `complete` when every candidate slice was read, `failed`
/// when one could not be.
typedef _Listings = ({
  List<Property> featured,
  List<Property> nearest,
  List<Property> candidates,
  bool complete,
  bool failed,
});

/// A feed that was loaded [at] a time.
class _KeptFeed {
  const _KeptFeed({
    required this.at,
    required this.complete,
    required this.featured,
    required this.nearest,
    required this.candidates,
    required this.history,
  });

  final DateTime at;
  final bool complete;
  final List<Property> featured;
  final List<Property> nearest;
  final List<Property> candidates;
  final List<Property> history;

  _KeptFeed withHistory(List<Property> history) => _KeptFeed(
      at: at,
      complete: complete,
      featured: featured,
      nearest: nearest,
      candidates: candidates,
      history: history);
}

/// A submitted sentence that set filters.
class SearchSentence {
  const SearchSentence({
    required this.text,
    required this.rest,
    required this.before,
    required this.applied,
    required this.chips,
  });

  /// The sentence as submitted, and the words of it that are searched for.
  final String text;
  final String rest;

  /// The student's own filters when it was submitted, and those it set.
  final FilterState before;
  final FilterState applied;

  /// The filters it set that are still in place, each removable.
  final List<SearchChip> chips;

  SearchSentence withChips(List<SearchChip> chips) =>
      SearchSentence(text: text, rest: rest, before: before, applied: applied, chips: chips);
}

class SearchState {
  const SearchState({this.query = '', this.filters = FilterState.defaults, this.sentence});

  /// An empty search that equals no other state, so that putting it in place is always announced: a
  /// cubit drops a state identical to its own, which two `const SearchState()` are.
  SearchState.fresh()
      : query = '',
        filters = FilterState.defaults,
        sentence = null;

  final String query;
  final FilterState filters;

  /// Present while filters set by a sentence are in place.
  final SearchSentence? sentence;

  /// The chips of the filters the sentence set.
  List<SearchChip> get chips => sentence?.chips ?? const [];

  /// A chip for every filter in place, however it was set.
  List<SearchChip> get activeChips => activeFilterChips(filters);

  /// The filters without those a sentence set: the student's own, which are remembered.
  FilterState get ownFilters =>
      chips.fold(filters, (f, chip) => revertSearchChip(f, sentence!.before, chip));

  /// The same search with a sentence read as plain words, while it is still as it was submitted;
  /// otherwise null.
  SearchState? get asTyped {
    final s = sentence;
    if (s == null || query != s.rest || !identical(filters, s.applied)) return null;
    return SearchState(query: s.text, filters: s.before);
  }

  SearchState copyWith({String? query, FilterState? filters}) => SearchState(
      query: query ?? this.query, filters: filters ?? this.filters, sentence: sentence);
}

/// [filters] with the university chosen as a filter: listings listed for it, measured from their
/// own campus again.
FilterState withUniversity(FilterState filters, String university) =>
    filters.copyWith(university: university, clearDistanceFrom: true);

/// Search text + filters shared by Home, Search, Map and Filters. Starts over when the signed-in
/// account changes. The filters and sort order are remembered on this device for each account,
/// without those that came from a typed sentence.
class SearchCubit extends Cubit<SearchState> {
  SearchCubit({SessionCubit? session, LocalStore? local})
      : _local = local,
        super(const SearchState()) {
    if (session != null) {
      _uid = session.state.profile?.id;
      _homeCampus = campusOf(session.state.profile);
      _sessionSub = session.stream.listen((s) {
        final uid = s.profile?.id;
        final campus = campusOf(s.profile);
        final moved = campus != _homeCampus;
        _homeCampus = campus;
        if (uid == _uid) {
          // A nearest-first search measured from the student's campus is asked again from the new one.
          if (moved && state.filters.measuredFrom(campus) != state.filters) emit(state.copyWith());
          return;
        }
        _uid = uid;
        // Fresh even when nothing was changed: the results of the account before are replaced.
        emit(SearchState.fresh());
        unawaited(_restore());
      });
      unawaited(_restore());
    }
  }

  final LocalStore? _local;
  String? _uid;
  String? _homeCampus;
  StreamSubscription<SessionState>? _sessionSub;

  /// The signed-in student's campus.
  String? get homeCampus => _homeCampus;

  /// The session is followed and nobody is signed in.
  bool get signedOut => _sessionSub != null && _uid == null;

  /// Counts the filter changes made here, so that saved filters read late do not replace newer ones.
  int _changes = 0;

  Future<void> _restore() async {
    final uid = _uid;
    final local = _local;
    if (uid == null || local == null) return;
    final changes = _changes;
    final saved = await local.read(uid, LocalStore.searchFilters);
    if (saved == null || isClosed || uid != _uid || changes != _changes) return;
    emit(state.copyWith(filters: FilterState.fromMap(saved)));
  }

  /// A change of filters made by the student, which is remembered.
  void _change(SearchState next) {
    _changes++;
    emit(next);
    final uid = _uid;
    if (uid != null) unawaited(_local?.write(uid, LocalStore.searchFilters, next.ownFilters.toMap()));
  }

  void setQuery(String q) => emit(state.copyWith(query: q));

  /// A search the student sent off. What it names (a university, type, gender, facility or price)
  /// becomes filters with a chip each, in place of those of an earlier sentence, and the other
  /// words are searched for. A search that names none of these is searched for as typed.
  void submit(String text) {
    final own = state.ownFilters;
    final parsed = parseSearch(text);
    final applied = applyParsedSearch(parsed, own);
    if (applied.chips.isEmpty) {
      // Searching for words the sentence ruled out would find exactly those, so they are left out.
      final query = parsed.excludes ? parsed.rest : text;
      if (query != state.query) setQuery(query);
      return;
    }
    _change(SearchState(
      query: parsed.rest,
      filters: applied.filters,
      sentence: SearchSentence(
        text: text,
        rest: parsed.rest,
        before: own,
        applied: applied.filters,
        chips: applied.chips,
      ),
    ));
  }

  /// Takes one filter away. One that a sentence set goes back to what it was before the sentence.
  void removeChip(SearchChip chip) {
    final sentence = state.sentence;
    final typed = sentence?.chips.where((c) => c.sameFilter(chip)).firstOrNull;
    if (sentence != null && typed != null) {
      _keep(
        removeSearchChip(state.filters, sentence.before, typed),
        sentence.chips.where((c) => c != typed).toList(),
      );
    } else {
      setFilters(dropUnusedCampus(state.filters, revertSearchChip(state.filters, FilterState.defaults, chip)));
    }
  }

  /// Shows [plain], the sentence searched for as typed (see [SearchState.asTyped]).
  void showAsTyped(SearchState plain) => emit(plain);

  void setFilters(FilterState f) =>
      // A filter the student changes is theirs from now on.
      _keep(f, state.chips.where((c) => !searchChipDiffers(state.filters, f, c)).toList());

  void _keep(FilterState filters, List<SearchChip> chips) => _change(SearchState(
        query: state.query,
        filters: filters,
        sentence: chips.isEmpty ? null : state.sentence?.withChips(chips),
      ));

  void updateFilters(FilterState Function(FilterState f) fn) => setFilters(fn(state.filters));
  void resetAll() => _change(SearchState.fresh());
  void resetFilters() => _change(SearchState(query: state.query));

  @override
  Future<void> close() {
    _sessionSub?.cancel();
    return super.close();
  }
}

/// One accumulated set of search results and what is needed to ask for the next page.
class SearchResults {
  const SearchResults({
    this.items = const [],
    this.cursor,
    this.hasMore = false,
    this.loading = false,
    this.loadingMore = false,
    this.failed = false,
  });

  final List<Property> items;
  final Object? cursor;

  /// The server reports more pages after [cursor]. Pages can be empty while this is true.
  final bool hasMore;

  /// The first page of a new search is in flight.
  final bool loading;

  /// A further page is in flight.
  final bool loadingMore;

  /// The last request failed; the UI offers a retry.
  final bool failed;

  /// Results that have a map position.
  List<Property> get mapped => [
        for (final p in items)
          if (p.lat != null && p.lng != null) p,
      ];

  SearchResults _copy({bool? loadingMore, bool? failed}) => SearchResults(
        items: items,
        cursor: cursor,
        hasMore: hasMore,
        loading: loading,
        loadingMore: loadingMore ?? this.loadingMore,
        failed: failed ?? this.failed,
      );
}

/// Paged search driven by [SearchCubit]. Text is debounced, responses to an older query are
/// ignored, and [loadMore] fetches one page per call. Nothing requests the next page by itself,
/// so a server page that comes back empty but "has more" is shown as a button, never a loop.
class SearchResultsCubit extends Cubit<SearchResults> {
  SearchResultsCubit({
    required SearchCubit search,
    required PropertyRepository properties,
    this.debounce = const Duration(milliseconds: 350),
    this.pageSize = 20,
  })  : _search = search,
        _properties = properties,
        super(const SearchResults(loading: true)) {
    _searchSub = search.stream.listen(_onSearch);
    unawaited(_runFresh());
  }

  final SearchCubit _search;
  final PropertyRepository _properties;
  final Duration debounce;
  final int pageSize;
  StreamSubscription<SearchState>? _searchSub;
  Timer? _timer;
  int _generation = 0;

  // The query the current results (and their pages) were fetched with.
  SearchState _active = const SearchState();

  /// The filters of [s] as they are sent: a nearest-first order over every university is measured
  /// from the student's campus.
  FilterState _asked(SearchState s) => s.filters.measuredFrom(_search.homeCampus);

  // The filters [_active] was sent with.
  FilterState _activeFilters = FilterState.defaults;

  // A search this cubit put in place after fetching its results.
  SearchState? _adopted;

  void _onSearch(SearchState next) {
    if (identical(next, _adopted)) return;
    // Anything still in flight belongs to the previous query.
    _generation++;
    _timer?.cancel();
    _timer = Timer(debounce, () => unawaited(_runFresh()));
  }

  /// Starts a new search with the current filters now. Pull-to-refresh awaits it.
  Future<void> refresh() {
    _timer?.cancel();
    return _runFresh();
  }

  Future<void> _runFresh() async {
    final gen = ++_generation;
    final s = _search.state;
    _active = s;
    final filters = _activeFilters = _asked(s);
    // Nobody signed in: nothing is read, so the database stays untouched while its cache is cleared.
    if (_search.signedOut) {
      if (!isClosed) emit(const SearchResults());
      return;
    }
    if (!isClosed) emit(const SearchResults(loading: true));
    try {
      final page = await _properties.search(filters, s.query, limit: pageSize);
      if (isClosed || gen != _generation) return;
      final plain = await _asTypedInstead(gen, nothing: page.items.isEmpty && !page.hasMore);
      if (isClosed || gen != _generation) return;
      emit(_merge(const [], plain ?? page));
    } catch (_) {
      if (isClosed || gen != _generation) return;
      emit(const SearchResults(failed: true));
    }
  }

  /// Fetches the next page of the current search. A no-op while a request runs, while a
  /// debounced search is pending, or when the server reports no cursor to continue from.
  Future<void> loadMore() async {
    final current = state;
    final cursor = current.cursor;
    if (!current.hasMore || cursor == null || current.loading || current.loadingMore) return;
    if (_timer?.isActive ?? false) return;
    final gen = _generation;
    emit(current._copy(loadingMore: true, failed: false));
    try {
      final page = await _properties.search(
        _activeFilters,
        _active.query,
        cursor: cursor,
        limit: pageSize,
      );
      if (isClosed || gen != _generation) return;
      final merged = _merge(current.items, page);
      final plain = await _asTypedInstead(gen, nothing: merged.items.isEmpty && !merged.hasMore);
      if (isClosed || gen != _generation) return;
      emit(plain == null ? merged : _merge(const [], plain));
    } catch (_) {
      if (isClosed || gen != _generation) return;
      emit(state._copy(loadingMore: false, failed: true));
    }
  }

  /// When the filters read from a sentence leave [nothing] at all, the sentence is searched for as
  /// typed. If that finds something, it takes the place of the search (without the chips) and its
  /// first page is returned; otherwise null, and the filters stay for the student to remove.
  Future<PropertyPage?> _asTypedInstead(int gen, {required bool nothing}) async {
    final asked = _active;
    final plain = asked.asTyped;
    if (!nothing || plain == null || !identical(_search.state, asked)) return null;
    final filters = _asked(plain);
    final page = await _properties.search(filters, plain.query, limit: pageSize);
    if (isClosed || gen != _generation || !identical(_search.state, asked)) return null;
    if (page.items.isEmpty && !page.hasMore) return null;
    _active = _adopted = plain;
    _activeFilters = filters;
    _search.showAsTyped(plain);
    return page;
  }

  /// [previous] followed by the new page, without duplicate listings.
  SearchResults _merge(List<Property> previous, PropertyPage page) {
    final seen = {for (final p in previous) p.id};
    final cursor = page.cursor;
    return SearchResults(
      items: [
        ...previous,
        for (final p in page.items)
          if (seen.add(p.id)) p,
      ],
      cursor: cursor,
      // A page with no cursor cannot be continued, so it is treated as the last one.
      hasMore: page.hasMore && cursor != null,
    );
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    _searchSub?.cancel();
    return super.close();
  }
}

/// Up to three saved properties selected for comparison. Cleared when the signed-in account
/// changes, and remembered on this device for each account.
class CompareCubit extends Cubit<List<String>> {
  CompareCubit({SessionCubit? session, LocalStore? local})
      : _local = local,
        super(const []) {
    if (session != null) {
      _uid = session.state.profile?.id;
      _sessionSub = session.stream.listen((s) {
        final uid = s.profile?.id;
        if (uid == _uid) return;
        _uid = uid;
        emit(const []);
        unawaited(_restore());
      });
      unawaited(_restore());
    }
  }

  static const _limit = 3;

  final LocalStore? _local;
  String? _uid;
  StreamSubscription<SessionState>? _sessionSub;

  /// Counts the changes made here, so that a saved selection read late does not replace a newer one.
  int _changes = 0;

  Future<void> _restore() async {
    final uid = _uid;
    final local = _local;
    if (uid == null || local == null) return;
    final changes = _changes;
    final saved = (await local.read(uid, LocalStore.compare))?['ids'];
    if (saved is! List || isClosed || uid != _uid || changes != _changes) return;
    emit(saved.whereType<String>().toSet().take(_limit).toList());
  }

  /// A change of the selection made by the student, which is remembered.
  void _change(List<String> next) {
    _changes++;
    emit(next);
    final uid = _uid;
    if (uid != null) unawaited(_local?.write(uid, LocalStore.compare, {'ids': next}));
  }

  /// Drops the selected ids that are not in [ids].
  void keepOnly(Set<String> ids) {
    if (!state.every(ids.contains)) _change(state.where(ids.contains).toList());
  }

  /// Returns false when the 3-item limit blocks adding [id].
  bool toggle(String id) {
    if (state.contains(id)) {
      _change(state.where((x) => x != id).toList());
      return true;
    }
    if (state.length >= _limit) return false;
    _change([...state, id]);
    return true;
  }

  @override
  Future<void> close() {
    _sessionSub?.cancel();
    return super.close();
  }
}

/// A card refused on the home screen's deck, as Undo and Redo need it.
class Refusal {
  const Refusal(this.listingId, this.side, [this.lesson]);

  final String listingId;

  /// The side of the screen the card left to: -1 the left, 1 the right.
  final int side;

  /// What the refusal taught; null where the app does not learn.
  final Lesson? lesson;
}

enum DeckMoveKind { refused, undone, redone }

/// The last thing that moved a card of the deck, for the deck to show. [serial] tells one move from
/// the next.
class DeckMove {
  const DeckMove(this.kind, this.listingId, this.side, this.serial);

  final DeckMoveKind kind;
  final String listingId;

  /// See [Refusal.side].
  final int side;
  final int serial;
}

/// The listings the student said they are not interested in, which are never recommended to them.
/// Remembered on this device for each account; signing out forgets them with everything else.
///
/// It also keeps, while the app runs, what was refused on the home screen's deck, so that each
/// refusal can be undone and redone. That history goes when the account changes.
class NotInterestedCubit extends Cubit<List<String>> {
  NotInterestedCubit({SessionCubit? session, LocalStore? local})
      : _local = local,
        super(const []) {
    if (session != null) {
      _uid = session.state.profile?.id;
      _sessionSub = session.stream.listen((s) {
        final uid = s.profile?.id;
        if (uid == _uid) return;
        _uid = uid;
        _forget();
        // A new list, so that the change is announced even when none was left out before.
        emit(<String>[]);
        unawaited(_restore());
      });
      unawaited(_restore());
    }
  }

  /// The most remembered; the oldest are forgotten first.
  static const limit = 200;

  /// The refusals that can be undone and those that can be redone, the latest last.
  final _refused = <Refusal>[];
  final _undone = <Refusal>[];

  /// The listings Undo brought back, the latest first.
  final _broughtBack = <String>[];
  DeckMove? _lastMove;
  int _moves = 0;

  /// The listings that lead the deck because Undo brought them back, until refused again.
  List<String> get broughtBack => List.unmodifiable(_broughtBack);

  DeckMove? get lastMove => _lastMove;

  /// How many of the listings [among] were refused on the deck and are still left out.
  int refusedCount(bool Function(String id) among) =>
      _refused.where((r) => state.contains(r.listingId) && among(r.listingId)).length;

  /// What [undo] would bring back: the latest refusal of a listing [among] those that may be shown
  /// now. Null when there is none.
  Refusal? undoable(bool Function(String id) among) =>
      _refused.reversed.where((r) => state.contains(r.listingId) && among(r.listingId)).firstOrNull;

  /// What [redo] would refuse again: the latest one undone among those that may be shown now.
  Refusal? redoable(bool Function(String id) among) =>
      _undone.reversed.where((r) => !state.contains(r.listingId) && among(r.listingId)).firstOrNull;

  /// Refuses the card of [id], which leaves to [side]. What was undone can no longer be redone.
  /// False when it is left out already.
  bool refuse(String id, {required int side, Lesson? lesson}) {
    if (state.contains(id)) return false;
    _refused.add(Refusal(id, side, lesson));
    if (_refused.length > limit) _refused.removeAt(0);
    _undone.clear();
    _broughtBack.remove(id);
    _moved(DeckMoveKind.refused, id, side);
    hide(id);
    return true;
  }

  /// Brings back the card [undoable] gives, and hands it to the caller.
  Refusal? undo(bool Function(String id) among) {
    final refusal = undoable(among);
    if (refusal == null) return null;
    _refused.remove(refusal);
    _undone.add(refusal);
    _broughtBack
      ..remove(refusal.listingId)
      ..insert(0, refusal.listingId);
    _moved(DeckMoveKind.undone, refusal.listingId, refusal.side);
    restore(refusal.listingId);
    return refusal;
  }

  /// Sends away again the card [redoable] gives, to the side it left to before.
  Refusal? redo(bool Function(String id) among) {
    final refusal = redoable(among);
    if (refusal == null) return null;
    _undone.remove(refusal);
    _refused.add(refusal);
    _broughtBack.remove(refusal.listingId);
    _moved(DeckMoveKind.redone, refusal.listingId, refusal.side);
    hide(refusal.listingId);
    return refusal;
  }

  /// Lets the ranking decide the order again, as a refresh of the feed does.
  void forgetBroughtBack() => _broughtBack.clear();

  void _moved(DeckMoveKind kind, String id, int side) => _lastMove = DeckMove(kind, id, side, ++_moves);

  void _forget() {
    _refused.clear();
    _undone.clear();
    _broughtBack.clear();
    _lastMove = null;
  }

  final LocalStore? _local;
  String? _uid;
  StreamSubscription<SessionState>? _sessionSub;

  /// Reset here since the saved list was asked for, which then no longer counts.
  int _resets = 0;

  /// Brought back here before the saved list was read.
  final _restored = <String>{};

  Future<void> _restore() async {
    final uid = _uid;
    final local = _local;
    _restored.clear();
    if (uid == null || local == null) return;
    final resets = _resets;
    final saved = (await local.read(uid, LocalStore.notInterested))?['ids'];
    if (saved is! List || isClosed || uid != _uid || resets != _resets) return;
    // Anything marked while the list was read is kept too.
    final earlier = saved.whereType<String>().where((id) => !state.contains(id) && !_restored.contains(id));
    final all = [...earlier, ...state];
    emit(all.length > limit ? all.sublist(all.length - limit) : all);
  }

  void _change(List<String> next) {
    emit(next);
    final uid = _uid;
    if (uid != null) unawaited(_local?.write(uid, LocalStore.notInterested, {'ids': next}));
  }

  void hide(String id) {
    _restored.remove(id);
    final next = [...state.where((x) => x != id), id];
    _change(next.length > limit ? next.sublist(next.length - limit) : next);
  }

  /// Undoes [hide].
  void restore(String id) {
    _restored.add(id);
    _change([
      for (final x in state)
        if (x != id) x,
    ]);
  }

  /// Every listing may be recommended again; there is then nothing to undo or redo.
  void reset() {
    _resets++;
    _forget();
    _change(<String>[]);
  }

  @override
  Future<void> close() {
    _sessionSub?.cancel();
    return super.close();
  }
}

/// The student's bookings and visits, live.
class StudentBookingsCubit extends UserListCubit<Booking> {
  StudentBookingsCubit({required super.session, required BookingRepository bookings})
      : super.paged(
          source: (me, limit) => bookings.watchForStudent(me.id, limit: limit),
          pageSize: PageSizes.bookings,
        );
}

abstract final class StudentRoutes {
  static const home = '/home';
  static const search = '/search';
  static const map = '/search/map';
  static const saved = '/saved';

  /// Saved as a page of its own, while the [saved] tab shows the roommate home.
  static const savedList = '/saved-list';
  static const filters = '/filters';
  static const compare = '/compare';
  static const recentlyViewed = '/recently-viewed';
  static const myBookings = '/my-bookings';

  /// [myBookings] opened on the card of that kind of request, and at the request [focus] when given.
  static String myBookingsOf(BookingKind kind, {String? focus}) =>
      Uri(path: myBookings, queryParameters: {'kind': kind.value, if (focus != null) 'focus': focus}).toString();
  static const assistant = '/assistant';
  static String property(String id) => '/property/$id';
  static String reviews(String id) => '/property/$id/reviews';
  static String booking(String id) => '/property/$id/book';
}

/// What a card hands to the details page it opens, so that its photo can move there: the listing as
/// the card had it, shown until the live one arrives, and the tag of the card's photo.
class ListingOpening {
  const ListingOpening({required this.preview, required this.photoTag});

  final Property preview;
  final String photoTag;
}

/// Records the view (counter + recently viewed) and opens the details page.
void openProperty(BuildContext context, String propertyId, {ListingOpening? from}) {
  final me = context.read<SessionCubit>().state.profile;
  context.services.actions.recordView(me, propertyId).catchError((_) {});
  context.read<LearningCubit?>()?.record(LearnedAction.opened, propertyId, listing: from?.preview);
  context.push(StudentRoutes.property(propertyId), extra: from);
}

/// Saves / unsaves a property with the prototype's toast.
Future<void> toggleFavorite(BuildContext context, String propertyId) async {
  final me = context.read<SessionCubit>().state.profile;
  if (me == null) return;
  final learning = context.read<LearningCubit?>();
  try {
    final saved = await context.services.actions.toggleFavorite(me, propertyId);
    if (saved) unawaited(learning?.record(LearnedAction.saved, propertyId));
    if (context.mounted) {
      showToast(context, saved ? context.l10n.favSaved : context.l10n.favRemoved, ToastType.info);
    }
  } catch (_) {
    if (context.mounted) showToast(context, context.l10n.favFailed, ToastType.error);
  }
}

/// Whether the listing is saved. Watches only that answer, so a card is rebuilt when its own heart
/// changes and not whenever anything else on the profile does (every opened listing writes one).
bool isFavorite(BuildContext context, String propertyId) =>
    context.select((SessionCubit c) => c.state.profile?.favorites.contains(propertyId) ?? false);
