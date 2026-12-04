import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

/// Loads the listings for [ids] (in that order; missing ones are skipped) and rebuilds with the result.
/// Reloads only when the list of ids really changes. Responses to an older list are ignored.
class PropertiesByIds extends StatefulWidget {
  const PropertiesByIds({super.key, required this.ids, required this.builder});

  final List<String> ids;
  final Widget Function(BuildContext context, AsyncSnapshot<List<Property>> snapshot) builder;

  @override
  State<PropertiesByIds> createState() => _PropertiesByIdsState();
}

class _PropertiesByIdsState extends State<PropertiesByIds> {
  AsyncSnapshot<List<Property>> _snapshot = const AsyncSnapshot<List<Property>>.waiting();
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant PropertiesByIds old) {
    super.didUpdateWidget(old);
    if (!listEquals(old.ids, widget.ids)) _load();
  }

  Future<void> _load() async {
    final gen = ++_generation;
    final ids = List<String>.of(widget.ids);
    if (ids.isEmpty) {
      // Called from initState or didUpdateWidget, so the build that follows picks this up.
      _snapshot = const AsyncSnapshot<List<Property>>.withData(ConnectionState.done, []);
      return;
    }
    try {
      final items = await context.services.properties.byIds(ids);
      if (!mounted || gen != _generation) return;
      setState(() => _snapshot = AsyncSnapshot<List<Property>>.withData(ConnectionState.done, items));
    } catch (error, stack) {
      if (!mounted || gen != _generation) return;
      setState(() => _snapshot = AsyncSnapshot<List<Property>>.withError(ConnectionState.done, error, stack));
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _snapshot);
}
