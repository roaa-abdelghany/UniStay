import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart';

import '../state/student_state.dart';
import '../widgets/property_cards.dart';

class _Entry {
  const _Entry(this.text, {this.mine = false, this.listings = const [], this.failed = false});

  final String text;
  final bool mine;
  final List<AssistantListing> listings;

  /// The question this answers could not be sent.
  final bool failed;
}

/// The chat with the UniStay assistant. The conversation lives only on this screen.
class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _entries = <_Entry>[];

  /// Quick replies from the last answer; null before the first one.
  List<String>? _suggestions;
  bool _waiting = false;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _showLatest() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        if (reduceMotionOf(context)) {
          _scroll.jumpTo(0);
        } else {
          _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
        }
      });

  Future<void> _send(String raw) async {
    final message = raw.trim();
    if (message.isEmpty || _waiting) return;
    final assistant = context.services.assistant;
    final language = context.read<SettingsCubit>().state.language.name;
    setState(() {
      _entries.add(_Entry(message, mine: true));
      _suggestions = const [];
      _waiting = true;
    });
    _input.clear();
    _showLatest();
    try {
      if (assistant == null) {
        throw const AppFailure('The assistant is not available right now.', code: FailureCodes.assistantFailed);
      }
      final reply = await assistant.ask(message, language: language);
      if (!mounted) return;
      setState(() {
        _entries.add(_Entry(reply.text, listings: reply.listings));
        _suggestions = reply.suggestions;
      });
    } on AppFailure catch (e) {
      if (mounted) setState(() => _entries.add(_Entry(failureText(context.l10n, e), failed: true)));
    } catch (_) {
      if (mounted) setState(() => _entries.add(_Entry(context.l10n.failureAssistantFailed, failed: true)));
    } finally {
      if (mounted) {
        setState(() => _waiting = false);
        _showLatest();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final suggestions =
        _suggestions ?? [l.assistantSuggestBudget, l.assistantSuggestGirls, l.assistantSuggestVisit, l.assistantSuggestSafety];
    final entries = [_Entry(l.assistantGreeting), ..._entries];
    return Scaffold(
      backgroundColor: p.background,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.assistantTitle, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            Text(l.assistantSubtitle, style: TextStyle(fontSize: 12, color: p.textSecondary)),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            // Newest at the bottom: the list is reversed, so it stays there as answers arrive.
            child: ListView.builder(
              controller: _scroll,
              reverse: true,
              padding: const EdgeInsets.all(16),
              itemCount: entries.length + (_waiting ? 1 : 0),
              itemBuilder: (context, i) {
                if (_waiting && i == 0) return const _Typing();
                final index = entries.length - 1 - (i - (_waiting ? 1 : 0));
                return _Appear(key: ValueKey(index), child: _Message(entry: entries[index]));
              },
            ),
          ),
          if (suggestions.isNotEmpty && !_waiting)
            // As tall as the text needs.
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  for (final (i, suggestion) in suggestions.indexed)
                    Padding(
                      padding: EdgeInsetsDirectional.only(start: i == 0 ? 0 : 8),
                      child: ChoicePill(
                        label: suggestion,
                        selected: false,
                        onTap: () => _send(suggestion),
                      ),
                    ),
                ],
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: UniTextField(
                      controller: _input,
                      hint: l.assistantInputHint,
                      maxLength: AssistantReply.maxMessageLength,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _send,
                    ),
                  ),
                  const SizedBox(width: 8),
                  CircleIconBtn(
                    icon: Icons.send_rounded,
                    size: 44,
                    iconSize: 18,
                    tooltip: l.assistantSend,
                    background: AppColors.primary,
                    foreground: Colors.white,
                    onPressed: () => _send(_input.text),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Fades and slides a message in once, unless the system asks for no animation.
class _Appear extends StatelessWidget {
  const _Appear({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, 12 * (1 - v)), child: child),
      ),
      child: child,
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.entry});

  final _Entry entry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final background = entry.mine ? AppColors.primary : (entry.failed ? p.dangerSoft : p.surface);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: entry.mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(16)),
              child: UserText(
                entry.text,
                style: TextStyle(fontSize: 14, height: 1.35, color: entry.mine ? Colors.white : p.textPrimary),
              ),
            ),
          ),
          for (final listing in entry.listings)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: _ListingCard(listing: listing),
            ),
        ],
      ),
    );
  }
}

class _ListingCard extends StatelessWidget {
  const _ListingCard({required this.listing});

  final AssistantListing listing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final km = listing.distanceKm;
    final from = listing.distanceFrom.isEmpty || listing.distanceFrom == listing.university
        ? null
        : listing.distanceFrom;
    return SurfaceCard(
      padding: const EdgeInsets.all(8),
      onTap: () => openProperty(context, listing.id),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(width: 72, height: 72, child: NetImage(url: listing.photo)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                UserText(listing.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w700, color: p.textPrimary)),
                Text(
                  [
                    context.inSentence(listing.area),
                    universityLabel(l, listing.university).split(',').first,
                    if (km != null)
                      from == null
                          ? [l.assistantDistance(formatKm(km)), walkingTimeText(l, km)].nonNulls.join(' · ')
                          : distanceText(l, km, from: from),
                  ].where((x) => x.isNotEmpty).join(' · '),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, color: p.textSecondary),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Expanded(
                      child: Text(l.priceMonthly(formatEgp(listing.monthlyRent)),
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.primaryText)),
                    ),
                    if (listing.reviewCount > 0) ...[
                      const Icon(Icons.star_rounded, size: 14, color: AppColors.amber300),
                      const SizedBox(width: 2),
                      Text(formatRating(listing.rating), style: TextStyle(fontSize: 14, color: p.textBody)),
                    ],
                  ],
                ),
                if (listing.inspection case final mark?)
                  Padding(padding: const EdgeInsets.only(top: 4), child: inspectedBadge(context, mark)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Three pulsing dots while the answer is on its way.
class _Typing extends StatefulWidget {
  const _Typing();

  @override
  State<_Typing> createState() => _TypingState();
}

class _TypingState extends State<_Typing> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: context.l10n.assistantTyping,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(16)),
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 3; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Opacity(
                      opacity: 0.3 + 0.7 * (1 - ((_controller.value * 3 - i) % 3 / 3)),
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(color: p.textSecondary, shape: BoxShape.circle),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
