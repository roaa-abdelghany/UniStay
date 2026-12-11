// Reading a list to its end, which figures that must be exact depend on.
import 'package:flutter_test/flutter_test.dart';
import 'package:unistay_core/unistay_core.dart';

/// Pages of [size] over the numbers 1 to [count]; records the document each page was asked after.
class _Source {
  _Source(this.count, this.size);
  final int count;
  final int size;
  final asked = <int?>[];

  Future<List<int>> fetch(int? after) async {
    asked.add(after);
    final from = after ?? 0;
    return [for (var i = from + 1; i <= count && i <= from + size; i++) i];
  }
}

void main() {
  for (final (count, pages) in [(0, 1), (1, 1), (9, 1), (10, 2), (11, 2), (35, 4), (40, 5)]) {
    test('$count records are all read in $pages pages of 10', () async {
      final source = _Source(count, 10);

      final read = await readEveryPage(fetch: source.fetch, pageSize: 10);

      expect(read, [for (var i = 1; i <= count; i++) i]);
      expect(source.asked, [null, for (var i = 1; i < pages; i++) i * 10]);
    });
  }

  test('a page that fails fails the read, rather than give the pages before it', () async {
    final source = _Source(35, 10);

    await expectLater(
      readEveryPage<int>(
        fetch: (after) => after == 20 ? Future.error(StateError('unavailable')) : source.fetch(after),
        pageSize: 10,
      ),
      throwsStateError,
    );
  });
}
