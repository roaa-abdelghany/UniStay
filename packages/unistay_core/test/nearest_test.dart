import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_domain/unistay_domain.dart';

import 'fakes.dart';

/// Listings in distance order; the names say whose they are.
List<Property> _listings(List<String> ids) =>
    [for (final id in ids) sampleListing(id: id, landlordId: id.split('-').first)];

Future<({List<String> ids, List<int> reads})> _pick(List<Property> all, {int limit = 10}) async {
  final reads = <int>[];
  final picked = await pickNearest<Property>(
    limit: limit,
    fetch: (after, n) async {
      final from = after == null ? 0 : all.indexOf(after) + 1;
      final page = all.skip(from).take(n).toList();
      reads.add(page.length);
      return page;
    },
    parse: (p) => p,
  );
  return (ids: [for (final p in picked) p.id], reads: reads);
}

void main() {
  test('one landlord with the 50 nearest listings gets two places; the others follow', () async {
    final all = _listings([
      for (var i = 0; i < 50; i++) 'greedy-$i',
      for (var i = 0; i < 12; i++) 'other$i-a',
    ]);

    final result = await _pick(all);

    expect(result.ids, [
      'greedy-0',
      'greedy-1',
      for (var i = 0; i < 8; i++) 'other$i-a',
    ]);
  });

  test('stops reading as soon as the list is full', () async {
    final all = _listings([for (var i = 0; i < 100; i++) 'owner$i-a']);
    final result = await _pick(all);
    expect(result.ids, hasLength(10));
    expect(result.reads, [20]);
  });

  test('with few landlords the spare places are filled, still in distance order', () async {
    final all = _listings(['a-1', 'a-2', 'a-3', 'a-4', 'b-1', 'a-5']);
    final result = await _pick(all, limit: 4);
    expect(result.ids, ['a-1', 'a-2', 'a-3', 'b-1']);
  });

  test('hidden listings take no place, and further ones are read instead', () async {
    final all = [
      for (final (i, p) in _listings([for (var i = 0; i < 40; i++) 'owner$i-a']).indexed)
        p.copyWith(hidden: i < 30),
    ];
    final result = await _pick(all);
    expect(result.ids, [for (var i = 30; i < 40; i++) 'owner$i-a']);
    expect(result.reads, [20, 20]);
  });

  test('never reads further than one landlord limit plus the list', () async {
    final all = _listings([for (var i = 0; i < 200; i++) 'a-$i']);
    final result = await _pick(all);
    expect(result.reads.fold(0, (sum, n) => sum + n), 60);
    expect(result.ids, [for (var i = 0; i < 10; i++) 'a-$i']);
  });
}
