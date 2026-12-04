import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:student_mobile/state/student_state.dart';
import 'package:unistay_domain/unistay_domain.dart';

import 'fakes.dart';

/// Lets debounced timers and completed futures run.
Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 40));

void main() {
  group('SearchResultsCubit paging', () {
    test('an empty page that reports more does not fetch again by itself', () async {
      // The first page has one listing; every later page is empty but still "has more" for a while.
      final repo = ScriptedSearchRepository((text, cursor, call) async {
        if (call == 1) {
          return PropertyPage(items: [sampleListing(id: 'a')], hasMore: true, cursor: 'c1');
        }
        return PropertyPage(items: const [], hasMore: call <= 3, cursor: 'c$call');
      });
      final search = SearchCubit();
      final cubit = SearchResultsCubit(search: search, properties: repo, debounce: const Duration(milliseconds: 1));
      addTearDown(search.close);
      addTearDown(cubit.close);
      await _settle();

      expect(repo.calls, hasLength(1));
      expect(cubit.state.items.map((p) => p.id), ['a']);
      expect(cubit.state.hasMore, isTrue);

      // Nothing else is requested until asked.
      await _settle();
      expect(repo.calls, hasLength(1));

      await cubit.loadMore();
      expect(repo.calls, hasLength(2));
      expect(cubit.state.items.map((p) => p.id), ['a']);
      expect(cubit.state.hasMore, isTrue);
      expect(cubit.state.loadingMore, isFalse);
    });

    test('a page without a cursor ends paging even if it says more', () async {
      final repo = ScriptedSearchRepository((text, cursor, call) async {
        return PropertyPage(items: [sampleListing(id: 'x$call')], hasMore: true);
      });
      final search = SearchCubit();
      final cubit = SearchResultsCubit(search: search, properties: repo, debounce: const Duration(milliseconds: 1));
      addTearDown(search.close);
      addTearDown(cubit.close);
      await _settle();

      expect(cubit.state.hasMore, isFalse);
      await cubit.loadMore();
      expect(repo.calls, hasLength(1));
    });

    test('loadMore appends the next page, with the cursor it was given, without duplicates', () async {
      final repo = ScriptedSearchRepository((text, cursor, call) async {
        if (call == 1) {
          return PropertyPage(items: [sampleListing(id: 'a'), sampleListing(id: 'b')], hasMore: true, cursor: 'p2');
        }
        return PropertyPage(items: [sampleListing(id: 'b'), sampleListing(id: 'c')], hasMore: false);
      });
      final search = SearchCubit();
      final cubit = SearchResultsCubit(search: search, properties: repo, debounce: const Duration(milliseconds: 1));
      addTearDown(search.close);
      addTearDown(cubit.close);
      await _settle();

      await cubit.loadMore();
      expect(repo.calls.last.cursor, 'p2');
      expect(cubit.state.items.map((p) => p.id), ['a', 'b', 'c']);
      expect(cubit.state.hasMore, isFalse);
    });

    test('a failed page is reported, and retrying asks for the same page again', () async {
      var fail = true;
      final repo = ScriptedSearchRepository((text, cursor, call) async {
        if (call == 1) {
          return PropertyPage(items: [sampleListing(id: 'a')], hasMore: true, cursor: 'p2');
        }
        if (fail) throw StateError('offline');
        return PropertyPage(items: [sampleListing(id: 'b')], hasMore: false);
      });
      final search = SearchCubit();
      final cubit = SearchResultsCubit(search: search, properties: repo, debounce: const Duration(milliseconds: 1));
      addTearDown(search.close);
      addTearDown(cubit.close);
      await _settle();

      await cubit.loadMore();
      expect(cubit.state.failed, isTrue);
      expect(cubit.state.items.map((p) => p.id), ['a']);

      fail = false;
      await cubit.loadMore();
      expect(cubit.state.failed, isFalse);
      expect(cubit.state.items.map((p) => p.id), ['a', 'b']);
      expect(repo.calls.map((c) => c.cursor), [null, 'p2', 'p2']);
    });
  });

  group('SearchResultsCubit searching', () {
    test('typing is debounced: only the last text is searched', () async {
      final repo = ScriptedSearchRepository(
        (text, cursor, call) async => const PropertyPage(items: [], hasMore: false),
      );
      final search = SearchCubit();
      final cubit = SearchResultsCubit(search: search, properties: repo, debounce: const Duration(milliseconds: 30));
      addTearDown(search.close);
      addTearDown(cubit.close);
      await _settle();
      expect(repo.calls.map((c) => c.text), ['']);

      search.setQuery('s');
      search.setQuery('su');
      search.setQuery('sun');
      await _settle();

      expect(repo.calls.map((c) => c.text), ['', 'sun']);
    });

    test('a response for an older query is ignored', () async {
      final slow = Completer<PropertyPage>();
      final repo = ScriptedSearchRepository((text, cursor, call) {
        if (text == 'old') return slow.future;
        return Future.value(PropertyPage(items: [sampleListing(id: 'new')], hasMore: false));
      });
      final search = SearchCubit();
      final cubit = SearchResultsCubit(search: search, properties: repo, debounce: const Duration(milliseconds: 5));
      addTearDown(search.close);
      addTearDown(cubit.close);
      await _settle();

      search.setQuery('old');
      await _settle();
      search.setQuery('new');
      await _settle();
      expect(cubit.state.items.map((p) => p.id), ['new']);

      slow.complete(PropertyPage(items: [sampleListing(id: 'stale')], hasMore: false));
      await _settle();
      expect(cubit.state.items.map((p) => p.id), ['new']);
    });
  });
}
