import 'package:flutter/material.dart';
import 'package:unistay_core/unistay_core.dart';
import 'package:unistay_design_system/unistay_design_system.dart';
import 'package:unistay_domain/unistay_domain.dart';

/// A short text in the current language, for the few words of the picker that are not in the translations.
String _tr(BuildContext context, String en, String ar) => context.l10n.localeName.startsWith('ar') ? ar : en;

/// Opens the list of Egyptian universities and institutes, with a search box and the four kinds (public,
/// national, private, institutes). Returns the stored name of the one chosen, or null when closed.
///
/// [includeAll] adds "All Universities" on top. [allowCustom] adds a row that lets the user write the name of a
/// university that is not in the list, which is returned as typed.
Future<String?> pickUniversity(
  BuildContext context, {
  String? selected,
  bool includeAll = false,
  bool allowCustom = false,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: context.palette.surface,
    builder: (_) => _UniversitySheet(selected: selected, includeAll: includeAll, allowCustom: allowCustom),
  );
}

class _UniversitySheet extends StatefulWidget {
  const _UniversitySheet({required this.selected, required this.includeAll, required this.allowCustom});

  final String? selected;
  final bool includeAll;
  final bool allowCustom;

  @override
  State<_UniversitySheet> createState() => _UniversitySheetState();
}

class _UniversitySheetState extends State<_UniversitySheet> {
  final _search = TextEditingController();
  String? _kind;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(String name) {
    final l = context.l10n;
    final query = _search.text.trim().toLowerCase();
    if (_kind != null && Catalog.kindOf(name) != _kind) return false;
    if (query.isEmpty) return true;
    return name.toLowerCase().contains(query) || universityLabel(l, name).toLowerCase().contains(query);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final names = [
      for (final u in Catalog.selectableUniversities)
        if (_matches(u)) u,
    ];
    final typed = _search.text.trim();
    final canAddTyped = widget.allowCustom && typed.length >= 3 && !Catalog.selectableUniversities.contains(typed);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.85,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SearchBox(
              controller: _search,
              hint: _tr(context, 'Search a university or institute', 'ابحث عن جامعة أو معهد'),
              clearTooltip: _tr(context, 'Clear', 'مسح'),
              showClear: _search.text.isNotEmpty,
              onChanged: (_) => setState(() {}),
              onClear: () => setState(_search.clear),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _kindChip(null, _tr(context, 'All', 'الكل')),
                for (final k in Catalog.universityKinds) _kindChip(k, universityKindLabel(l, k)),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                if (widget.includeAll && typed.isEmpty && _kind == null)
                  _row(Catalog.allUniversities, universityLabel(l, Catalog.allUniversities), null),
                for (final u in names) _row(u, universityLabel(l, u), Catalog.kindOf(u)),
                if (canAddTyped)
                  ListTile(
                    leading: const Icon(Icons.add_circle_outline_rounded, color: AppColors.primary),
                    title: Text(_tr(context, 'Use "$typed"', 'استخدم "$typed"')),
                    subtitle: Text(_tr(context, 'A university that is not in the list', 'جامعة غير موجودة في القائمة')),
                    onTap: () => Navigator.pop(context, typed),
                  ),
                if (names.isEmpty && !canAddTyped)
                  Padding(
                    padding: const EdgeInsets.all(32),
                    child: Center(
                      child: Text(
                        widget.allowCustom
                            ? _tr(context, 'No match. Type at least 3 letters to add it yourself.',
                                'لا توجد نتيجة. اكتب 3 حروف على الأقل لإضافتها بنفسك.')
                            : _tr(context, 'No match', 'لا توجد نتيجة'),
                        style: TextStyle(color: p.textMuted),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _kindChip(String? kind, String label) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: _kind == kind,
          onSelected: (_) => setState(() => _kind = kind),
        ),
      );

  Widget _row(String name, String label, String? kind) {
    final p = context.palette;
    final chosen = name == widget.selected;
    return ListTile(
      title: Text(label, style: TextStyle(fontWeight: chosen ? FontWeight.w700 : FontWeight.w500, color: p.textPrimary)),
      subtitle: kind == null ? null : Text(universityKindLabel(context.l10n, kind), style: TextStyle(color: p.textMuted)),
      trailing: chosen ? const Icon(Icons.check_circle_rounded, color: AppColors.primary) : null,
      onTap: () => Navigator.pop(context, name),
    );
  }
}

/// A field that looks like [UniDropdown] and opens [pickUniversity].
class UniversityField extends StatelessWidget {
  const UniversityField({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
    this.includeAll = false,
    this.allowCustom = false,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final String? label;
  final bool includeAll;
  final bool allowCustom;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final box = InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final picked = await pickUniversity(context, selected: value, includeAll: includeAll, allowCustom: allowCustom);
        if (picked != null) onChanged(picked);
      },
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: p.surfaceMuted,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: p.borderStrong),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(universityLabel(context.l10n, value),
                  style: TextStyle(fontSize: 14, color: p.textPrimary), maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
            Icon(Icons.keyboard_arrow_down_rounded, color: p.textSecondary),
          ],
        ),
      ),
    );
    if (label == null) return box;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [FieldLabel(label!), box],
    );
  }
}
