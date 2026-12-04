// What the listing page says beyond the listing itself: how long its landlord takes to reply, and
// how the rent compares with that of similar listings. Each shows nothing while it is not known, or
// when there is too little to say.
import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

/// "Usually replies within about 3 hours", from the figure the server keeps for the landlord.
class ReplyTimeLine extends StatefulWidget {
  const ReplyTimeLine({super.key, required this.landlordId});

  final String landlordId;

  @override
  State<ReplyTimeLine> createState() => _ReplyTimeLineState();
}

class _ReplyTimeLineState extends State<ReplyTimeLine> {
  late Future<ReplyTime?> _time = _read();

  Future<ReplyTime?> _read() async {
    try {
      return await context.services.users.replyTime(widget.landlordId);
    } catch (_) {
      return null;
    }
  }

  @override
  void didUpdateWidget(ReplyTimeLine old) {
    super.didUpdateWidget(old);
    if (old.landlordId != widget.landlordId) _time = _read();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<ReplyTime?>(
        future: _time,
        builder: (context, snapshot) {
          final time = snapshot.data;
          if (time == null) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(replyTimeText(context.l10n, time),
                style: TextStyle(fontSize: 14, color: context.palette.textSecondary)),
          );
        },
      );
}

/// How the rent compares with that of at least [PriceGuide.minimumListings] similar listings.
class PriceGuideCard extends StatefulWidget {
  const PriceGuideCard({super.key, required this.property});

  final Property property;

  @override
  State<PriceGuideCard> createState() => _PriceGuideCardState();
}

class _PriceGuideCardState extends State<PriceGuideCard> {
  /// Null until the card's place has been scrolled into view: nothing is read before that.
  Future<List<Property>>? _others;
  ScrollPosition? _scroll;

  Future<List<Property>> _read() async {
    try {
      return await context.services.properties.comparable(widget.property);
    } catch (_) {
      return const [];
    }
  }

  /// What decides which listings are comparable.
  static (String, String, String, PropertyType) _group(Property p) => (p.id, p.area, p.university, p.type);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The size of the screen may have changed too.
    MediaQuery.sizeOf(context);
    final position = Scrollable.maybeOf(context)?.position;
    if (position != _scroll) {
      _scroll?.removeListener(_look);
      _scroll = position?..addListener(_look);
    }
    _lookAfterFrame();
  }

  void _lookAfterFrame() => WidgetsBinding.instance.addPostFrameCallback((_) => _look());

  /// Reads once the card's place is on screen.
  void _look() {
    if (!mounted || _others != null) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    if (box.localToGlobal(Offset.zero).dy > MediaQuery.sizeOf(context).height) return;
    setState(() {
      _others = _read();
    });
  }

  @override
  void didUpdateWidget(PriceGuideCard old) {
    super.didUpdateWidget(old);
    if (_group(old.property) != _group(widget.property)) {
      _others = null;
      _lookAfterFrame();
    }
  }

  @override
  void dispose() {
    _scroll?.removeListener(_look);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Property>>(
        future: _others,
        builder: (context, snapshot) {
          // Worked out on each build: the rent shown may change while the page is open.
          final guide = PriceGuide.of(widget.property, snapshot.data ?? const []);
          if (guide == null) return const SizedBox.shrink();
          final p = context.palette;
          final l = context.l10n;
          final typical = formatEgp(guide.typicalRent);
          final verdict = guide.isTypical
              ? l.priceGuideTypical(typical)
              : guide.percent < 0
                  ? l.priceGuideBelow(-guide.percent, typical)
                  : l.priceGuideAbove(guide.percent, typical);
          final basis = switch (guide.scope) {
            PriceScope.area => l.priceGuideArea(guide.count, context.inSentence(widget.property.area)),
            PriceScope.university =>
              l.priceGuideUniversity(guide.count, universityLabel(l, widget.property.university)),
          };
          return Container(
            key: const Key('price-guide'),
            width: double.infinity,
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: p.surfaceMuted, borderRadius: BorderRadius.circular(12)),
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.priceGuideTitle, style: TextStyle(fontSize: 12, color: p.textSecondary)),
                  const SizedBox(height: 2),
                  Text(verdict,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary)),
                  const SizedBox(height: 2),
                  Text(basis, style: TextStyle(fontSize: 14, color: p.textSecondary)),
                ],
              ),
            ),
          );
        },
      );
}
