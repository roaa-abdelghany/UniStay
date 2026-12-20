import 'dart:async';

/// A value now and again every [every] while someone listens (the API has no push yet). An error is passed on once
/// and the stream goes on; reads never pile up if one is slow.
Stream<T> pollStream<T>(Future<T> Function() read, Duration every) {
  late final StreamController<T> c;
  Timer? timer;
  var busy = false;
  Future<void> tick() async {
    if (busy || c.isClosed) return;
    busy = true;
    try {
      final v = await read();
      if (!c.isClosed) c.add(v);
    } on Object catch (e, s) {
      if (!c.isClosed) c.addError(e, s);
    } finally {
      busy = false;
    }
  }

  c = StreamController<T>(
    onListen: () {
      tick();
      timer = Timer.periodic(every, (_) => tick());
    },
    onCancel: () => timer?.cancel(),
  );
  return c.stream;
}
