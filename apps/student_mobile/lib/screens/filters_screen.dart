import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';
import 'package:unistay_shared_features/unistay_shared_features.dart' show OptionalDayField, UniversityField;

import '../state/student_state.dart';

class FiltersScreen extends StatelessWidget {
  const FiltersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final f = context.watch<SearchCubit>().state.filters;
    void update(FilterState Function(FilterState) fn) => context.read<SearchCubit>().updateFilters(fn);

    Widget h(String t) => Text(t, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary));

    return Scaffold(
      backgroundColor: p.surface,
      appBar: SubHeader(
        title: context.l10n.filtersTitle,
        trailing: TextButton(
          onPressed: () => context.read<SearchCubit>().resetFilters(),
          child: Text(context.l10n.commonReset,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        children: [
          _Heading(
            h(context.l10n.filtersRentRange),
            Text(
              f.maxRent >= FilterState.rentSliderMax
                  ? context.l10n.filtersAnyPrice
                  : context.l10n.filtersUpTo(formatEgp(f.maxRent)),
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.primaryText),
            ),
          ),
          Slider(
            min: FilterState.rentSliderMin.toDouble(),
            max: FilterState.rentSliderMax.toDouble(),
            divisions: 34,
            value: f.maxRent.clamp(FilterState.rentSliderMin, FilterState.rentSliderMax).toDouble(),
            onChanged: (v) => update((x) => x.copyWith(maxRent: v.round())),
          ),
          _Heading(
            Text(formatEgp(FilterState.rentSliderMin),
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: p.textSecondary)),
            Text('${formatEgp(FilterState.rentSliderMax)}+',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: p.textSecondary)),
          ),
          const SizedBox(height: 24),
          h(context.l10n.filtersPropertyType),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoicePill(
                label: context.l10n.commonAny,
                selected: f.type == null,
                onTap: () => update((x) => x.copyWith(clearType: true)),
              ),
              for (final t in PropertyType.values)
                ChoicePill(
                    label: t.localized(context.l10n),
                    selected: f.type == t,
                    onTap: () => update((x) => x.copyWith(type: t))),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    h(context.l10n.filtersFurnishing),
                    const SizedBox(height: 8),
                    UniDropdown<FurnishedFilter>(
                      value: f.furnished,
                      items: FurnishedFilter.values,
                      labelOf: (x) => x.localized(context.l10n),
                      fontSize: 14,
                      bold: true,
                      dense: true,
                      onChanged: (v) => update((x) => x.copyWith(furnished: v)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    h(context.l10n.filtersMinRooms),
                    const SizedBox(height: 8),
                    UniDropdown<int>(
                      value: f.minRooms,
                      items: const [1, 2, 3, 4],
                      labelOf: (n) => context.l10n.filtersMinRoomsValue(n),
                      fontSize: 14,
                      bold: true,
                      dense: true,
                      onChanged: (v) => update((x) => x.copyWith(minRooms: v)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          _Heading(
            h(context.l10n.filtersMaxDistance),
            Text(
              f.maxDistance >= FilterState.distanceSliderMax
                  ? context.l10n.filtersAnyDistance
                  : context.l10n.commonDistanceKm(formatKm(f.maxDistance)),
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.primaryText),
            ),
          ),
          Slider(
            min: 0.5,
            max: FilterState.distanceSliderMax,
            divisions: 19,
            value: f.maxDistance.clamp(0.5, FilterState.distanceSliderMax).toDouble(),
            onChanged: (v) => update((x) => x.copyWith(maxDistance: (v * 2).round() / 2)),
          ),
          const SizedBox(height: 8),
          UniversityField(
            key: const Key('measured-from'),
            label: context.l10n.filtersMeasuredFrom,
            value: f.distanceFrom ?? context.l10n.filtersOwnCampus,
            // A distance from one campus counts the listings of every university.
            onChanged: (u) => update((x) => x.copyWith(distanceFrom: u, university: Catalog.allUniversities)),
          ),
          if (f.distanceFrom != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => update((x) => x.copyWith(clearDistanceFrom: true)),
                child: Text(context.l10n.filtersOwnCampus),
              ),
            ),
          const SizedBox(height: 4),
          Text(context.l10n.filtersMeasuredFromNote, style: TextStyle(fontSize: 14, color: p.textMuted)),
          const SizedBox(height: 16),
          h(context.l10n.filtersFacilities),
          Text(context.l10n.filtersSelectAll, style: TextStyle(fontSize: 14, color: p.textMuted)),
          const SizedBox(height: 12),
          // Compact chips, as many to a line as fit.
          Wrap(
            spacing: 8,
            children: [
              for (final a in Catalog.amenities)
                ChoicePill(
                  key: Key('facility-${a.id}'),
                  icon: AmenityIcons.of(a.id),
                  label: amenityLabel(context.l10n, a.id, short: true),
                  selected: f.amenities.contains(a.id),
                  fontSize: 14,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  onTap: () => update((x) => x.copyWith(
                        amenities: x.amenities.contains(a.id)
                            ? x.amenities.where((y) => y != a.id).toList()
                            : [...x.amenities, a.id],
                      )),
                ),
            ],
          ),
          const SizedBox(height: 24),
          h(context.l10n.filtersNear),
          Text(context.l10n.filtersNearHint, style: TextStyle(fontSize: 14, color: p.textMuted)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoicePill(
                key: const Key('near-any'),
                label: context.l10n.commonAny,
                selected: f.near == null,
                onTap: () => update((x) => x.copyWith(clearNear: true)),
              ),
              for (final t in NearbyServiceType.values)
                ChoicePill(
                  key: Key('near-${t.value}'),
                  label: t.localized(context.l10n),
                  selected: f.near == t,
                  onTap: () => update((x) => x.copyWith(near: t)),
                ),
            ],
          ),
          const SizedBox(height: 24),
          h(context.l10n.moveInLabel),
          const SizedBox(height: 8),
          OptionalDayField(
            value: f.moveIn,
            emptyText: context.l10n.moveInAnyDate,
            onChanged: (day) => update((x) => day == null ? x.copyWith(clearMoveIn: true) : x.copyWith(moveIn: day)),
          ),
          const SizedBox(height: 24),
          h(context.l10n.commonGender),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final g in GenderPref.values) ...[
                Expanded(
                  child: ChoicePill(
                    label: g.localized(context.l10n),
                    selected: f.gender == g,
                    onTap: () => update((x) => x.copyWith(gender: g)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
                if (g != GenderPref.values.last) const SizedBox(width: 8),
              ],
            ],
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(color: p.surface, border: Border(top: BorderSide(color: p.border))),
        padding: const EdgeInsets.all(16),
        child: SafeArea(
          top: false,
          child: PrimaryButton(
            // The server does not give a total count, so no number is shown.
            label: context.l10n.filtersShowResults,
            fontSize: 14,
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go(StudentRoutes.search);
              }
            },
          ),
        ),
      ),
    );
  }
}

/// A section's heading with its value at the end; the value moves under it where both do not fit.
class _Heading extends StatelessWidget {
  const _Heading(this.title, this.value);

  final Widget title;
  final Widget value;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [title, value],
        ),
      );
}
