import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

import 'fakes.dart';

/// An in-memory "server": ids come back in this order, [limit] at a time, after the cursor.
void main() {
  final docs = [for (var i = 0; i < 10; i++) 'p$i'];
  late List<String?> fetchCalls;

  setUp(() => fetchCalls = []);

  Future<PropertyPage> search({
    String? cursor,
    int limit = 3,
    int maxTrips = 5,
    List<String> server = const [],
    bool Function(String id) keep = _keepAll,
  }) =>
      pageSearch<String>(
        cursor: cursor,
        limit: limit,
        maxTrips: maxTrips,
        fetch: (after, n) async {
          fetchCalls.add(after);
          final start = after == null ? 0 : server.indexOf(after) + 1;
          return server.skip(start).take(n).toList();
        },
        parse: (id) => sampleListing(id: id),
        filter: (parsed) => parsed.where((p) => keep(p.id)).toList(),
      );

  test('stops as soon as a page has enough matches, with the last raw document as cursor', () async {
    final page = await search(server: docs, limit: 3);

    expect(page.items.map((p) => p.id), ['p0', 'p1', 'p2']);
    expect(page.cursor, 'p2');
    expect(page.hasMore, isTrue);
    expect(fetchCalls, [null]);
  });

  test('paging through the results returns every match once, in server order', () async {
    bool even(String id) => int.parse(id.substring(1)).isEven;
    final collected = <String>[];
    String? cursor;
    var pages = 0;
    var hasMore = true;
    while (hasMore) {
      final page = await search(server: docs, cursor: cursor, keep: even);
      collected.addAll(page.items.map((p) => p.id));
      cursor = page.cursor as String?;
      hasMore = page.hasMore;
      pages++;
      expect(pages, lessThan(10), reason: 'paging must terminate');
    }

    expect(collected, ['p0', 'p2', 'p4', 'p6', 'p8']);
  });

  test('gives up after five round trips with no matches, and keeps the advanced cursor', () async {
    final page = await search(server: [for (var i = 0; i < 30; i++) 'p$i'], keep: (_) => false);

    expect(page.items, isEmpty);
    expect(fetchCalls.length, 5);
    expect(page.cursor, 'p14');
    expect(page.hasMore, isTrue, reason: 'the server still has documents');
  });

  test('an empty server result ends the search without a cursor', () async {
    final page = await search(server: const []);

    expect(page.items, isEmpty);
    expect(page.cursor, isNull);
    expect(page.hasMore, isFalse);
  });

  test('a short last page reports that there is nothing more', () async {
    final page = await search(server: ['p0', 'p1'], limit: 5);

    expect(page.items.map((p) => p.id), ['p0', 'p1']);
    expect(page.hasMore, isFalse);
  });
}

bool _keepAll(String id) => true;
