import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../home_game/home_map.dart';
import '../home_game/home_view.dart';
import '../home_game/pixel_food.dart';
import '../state/roommate_cubit.dart';
import 'alarm_screens.dart';
import 'fridge_sheet.dart';
import 'saved_screens.dart';
import 'tasks_sheet.dart';

/// The third tab: the roommate home once the student has moved in, and until then Saved.
class SavedOrRoomTab extends StatelessWidget {
  const SavedOrRoomTab({super.key});

  @override
  Widget build(BuildContext context) {
    final home = context.watch<RoommateCubit?>()?.state.home;
    return home == null ? const SavedScreen() : RoommateHomeScreen(home: home);
  }
}

String _statusLabel(AppLocalizations l, HomeStatus status) => switch (status) {
      HomeStatus.home => l.roomStatusHome,
      HomeStatus.studying => l.roomStatusStudying,
      HomeStatus.sleeping => l.roomStatusSleeping,
      HomeStatus.cooking => l.roomStatusCooking,
      HomeStatus.cleaning => l.roomStatusCleaning,
      HomeStatus.away => l.roomStatusAway,
    };

HomeStatus _statusOf(Roommate m) => HomeStatus.values.asNameMap()[m.status] ?? HomeStatus.home;

class RoommateHomeScreen extends StatelessWidget {
  const RoommateHomeScreen({super.key, required this.home});

  final RoommateHome home;

  Future<void> _choose(BuildContext context, HomeStatus status) async {
    final saved = await context.read<RoommateCubit>().setStatus(status.name);
    if (!saved && context.mounted) showToast(context, context.l10n.roomStatusFailed, ToastType.error);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    // The same order for every roommate, so that each looks the same to all of them.
    final members = [...home.members]..sort((a, b) => a.id.compareTo(b.id));
    final me = members.where((m) => m.me).firstOrNull;
    String who(Roommate m) => m.me ? l.roomYou(m.name) : m.name;
    final alarm = home.alarm;
    final alarmOn = alarm?.open ?? false;
    // While the alarm is on, whoever is at home gathers at the fridge.
    HomeStatus shown(Roommate m) {
      final status = _statusOf(m);
      return alarmOn && status != HomeStatus.away ? HomeStatus.cooking : status;
    }
    final heading = TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.textPrimary);

    return Scaffold(
      backgroundColor: p.background,
      appBar: TitleHeader(title: l.roomTitle),
      body: RefreshIndicator(
        onRefresh: () => context.read<RoommateCubit>().refresh(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (home.title.isNotEmpty) ...[
                      Text(home.title, style: heading),
                      const SizedBox(height: 8),
                    ],
                    Container(
                      // A red frame while the alarm is on.
                      foregroundDecoration: alarmOn
                          ? BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFD32F2F), width: 5))
                          : null,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: HomeView(
                          semanticLabel: l.roomPicture,
                          onFridge: () => openFridge(context),
                          onBoard: () => openTasks(context),
                          members: [
                            for (final m in members)
                              HomeMember(id: m.id, name: m.name, status: shown(m), me: m.me),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (alarm != null) ...[
                      _AlarmCard(
                        home: home,
                        alarm: alarm,
                        onTap: () => openCase(context, context.read<RoommateCubit>()),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (!alarmOn) ...[
                      AlarmButton(
                        onPressed: home.members.length < 2
                            ? null
                            : () => raiseAlarm(context, context.read<RoommateCubit>()),
                      ),
                      const SizedBox(height: 12),
                    ],
                    _FridgeCard(count: home.fridge.length, onTap: () => openFridge(context)),
                    const SizedBox(height: 8),
                    TasksCard(board: home.chores, onTap: () => openTasks(context)),
                    const SizedBox(height: 16),
                    if (me != null) ...[
                      Text(l.roomStatusHeading, style: heading),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final status in HomeStatus.values)
                            ChoiceChip(
                              label: Text(_statusLabel(l, status)),
                              selected: _statusOf(me) == status,
                              onSelected: (_) => _choose(context, status),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],
                    Text(l.roomRoommates, style: heading),
                    const SizedBox(height: 4),
                    for (final m in members)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(who(m), style: TextStyle(color: p.textPrimary)),
                        trailing: Text(_statusLabel(l, _statusOf(m)), style: TextStyle(color: p.textSecondary)),
                      ),
                    if (members.length < 2) Text(l.roomAlone, style: TextStyle(color: p.textSecondary)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The way into the fridge for those who do not tap the picture.
class _FridgeCard extends StatelessWidget {
  const _FridgeCard({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Material(
      color: p.surface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12), side: BorderSide(color: p.border)),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        key: const Key('open-fridge'),
        onTap: onTap,
        leading: Icon(Icons.kitchen_rounded, color: p.primaryText),
        title: Text(l.fridgeTitle, style: TextStyle(fontWeight: FontWeight.w700, color: p.textPrimary)),
        subtitle: Text(l.fridgeCount(count), style: TextStyle(color: p.textSecondary)),
        trailing: Icon(Icons.chevron_right_rounded, color: p.textSecondary),
      ),
    );
  }
}

/// The alarm that is on, or how the last one ended.
class _AlarmCard extends StatelessWidget {
  const _AlarmCard({required this.home, required this.alarm, required this.onTap});

  final RoommateHome home;
  final FridgeAlarm alarm;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final open = alarm.open;
    final next = !open ? l.alarmSeeResult : (alarm.iAnswered ? l.alarmWaiting : l.alarmFind);
    return Material(
      color: p.surface,
      shape: RoundedRectangleBorder(
          side: BorderSide(color: open ? const Color(0xFFD32F2F) : p.borderStrong, width: open ? 3 : 2)),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        key: const Key('alarm-card'),
        onTap: onTap,
        leading: PixelArt(open ? sirenArt : foodArt[foodFor(alarm.item)]!, size: 40),
        title: Text(open ? alarmHeadline(home, alarm, l) : alarmVerdict(home, alarm, l),
            style: TextStyle(fontWeight: FontWeight.w800, color: p.textPrimary)),
        subtitle: Text(next, style: TextStyle(color: p.primaryText, fontWeight: FontWeight.w700)),
        trailing: Icon(Icons.chevron_right_rounded, color: p.textSecondary),
      ),
    );
  }
}
