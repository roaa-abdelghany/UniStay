import 'json_utils.dart';

/// An administrator's mark that a listing was inspected, stored as `properties/{id}.inspection`.
/// Only administrators write it; the server removes it when the listing's title or place changes.
class Inspection {
  const Inspection({required this.date, required this.note, required this.at});

  static const maxNoteLength = 200;

  /// The day of the inspection, `yyyy-MM-dd`.
  final String date;

  /// What the administrator checked. Every signed-in user can read it.
  final String note;

  /// When the mark was recorded, in milliseconds.
  final int at;

  static final _day = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  /// The latest day a mark recorded at [now] may carry: today as the rules count it, two hours ahead
  /// of UTC.
  static DateTime latestDay(DateTime now) {
    final ahead = now.toUtc().add(const Duration(hours: 2));
    return DateTime(ahead.year, ahead.month, ahead.day);
  }

  Map<String, dynamic> toMap() => {'date': date, 'note': note, 'at': at};

  /// The mark in [value], or null unless it names a day.
  static Inspection? fromValue(Object? value) {
    if (value is! Map) return null;
    final date = readStringOrNull(value['date']);
    if (date == null || !_day.hasMatch(date)) return null;
    return Inspection(date: date, note: readStringOrNull(value['note']) ?? '', at: readMillis(value['at']));
  }
}
