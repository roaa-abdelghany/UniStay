import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

import '../state/student_state.dart';

/// The filters in place, each with a button to remove it. Takes no room when there are none.
/// Shown wherever search results are listed.
class SearchFilterChips extends StatelessWidget {
  const SearchFilterChips({super.key, this.padding = EdgeInsets.zero, this.floating = false});

  final EdgeInsets padding;

  /// Over the map: the chips get a shadow.
  final bool floating;

  static String _label(AppLocalizations l, SearchChip chip, FilterState f) => switch (chip.kind) {
        SearchChipKind.university => shortUniversityLabel(l, f.university),
        SearchChipKind.type => (f.type ?? PropertyType.apartment).localized(l),
        SearchChipKind.gender => f.gender.localized(l),
        SearchChipKind.furnished => f.furnished.localized(l),
        SearchChipKind.amenity => amenityLabel(l, chip.amenity, short: true),
        SearchChipKind.price => _price(l, f),
        SearchChipKind.walk || SearchChipKind.walkFrom => f.distanceFrom == null
            ? l.chipWalk(f.maxWalkMinutes ?? 0)
            : l.chipWalkFrom(f.maxWalkMinutes ?? 0, shortUniversityLabel(l, f.distanceFrom!)),
        SearchChipKind.distance => f.distanceFrom == null
            ? l.chipWithinKm(formatKm(f.maxDistance))
            : l.chipWithinKmOf(formatKm(f.maxDistance), shortUniversityLabel(l, f.distanceFrom!)),
        SearchChipKind.campus => l.searchDistancesFrom(shortUniversityLabel(l, f.distanceFrom ?? '')),
        SearchChipKind.rooms => l.filtersMinRoomsValue(f.minRooms),
        SearchChipKind.near => l.chipNear(f.near?.localized(l) ?? ''),
        SearchChipKind.moveIn => l.chipMoveIn(isoDateText(l, f.moveIn ?? '')),
      };

  static String _price(AppLocalizations l, FilterState f) {
    final capped = f.maxRent < FilterState.rentSliderMax;
    if (f.minRent > 0) {
      return capped
          ? l.searchPriceBetween(formatEgp(f.minRent), formatEgp(f.maxRent))
          : l.searchPriceFrom(formatEgp(f.minRent));
    }
    return capped ? l.filtersUpTo(formatEgp(f.maxRent)) : l.filtersAnyPrice;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final search = context.watch<SearchCubit>().state;
    final chips = search.activeChips;
    if (chips.isEmpty) return const SizedBox.shrink();
    // The limits are worded for the campus they are measured from, which a nearest-first order
    // fills in.
    final filters = search.filters.measuredFrom(campusOf(context.watch<SessionCubit>().state.profile));
    final cubit = context.read<SearchCubit>();
    return Padding(
      padding: padding,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (i, chip) in chips.indexed)
                Padding(
                  key: ValueKey(chip),
                  padding: EdgeInsetsDirectional.only(start: i == 0 ? 0 : 6),
                  // The whole chip removes the filter: a cross of its own would be too small to touch.
                  child: InputChip(
                    label: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_label(context.l10n, chip, filters)),
                        const SizedBox(width: 6),
                        Icon(Icons.close_rounded, size: 16, color: p.primaryText),
                      ],
                    ),
                    labelStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.primaryText),
                    backgroundColor: floating ? p.surface : p.primarySoft,
                    elevation: floating ? 2 : 0,
                    side: BorderSide(color: p.borderStrong),
                    shape: const StadiumBorder(),
                    tooltip: context.l10n.searchRemoveFilter(_label(context.l10n, chip, filters)),
                    onPressed: () => cubit.removeChip(chip),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
