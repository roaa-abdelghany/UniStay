import '../enums.dart';
import '../models/booking.dart';

/// One day of a landlord's agenda: the accepted visits and move-ins on [date] (`yyyy-MM-dd`), in the
/// order of the day.
class AgendaDay {
  const AgendaDay(this.date, this.items);

  final String date;
  final List<Booking> items;
}

/// The accepted visits and move-ins that start from [today] to [days] days later (both included),
/// by day, earliest first. A request that is not accepted is not on the agenda, and neither is a
/// stay that began before [today]. [today] is `yyyy-MM-dd`.
List<AgendaDay> agendaFor(Iterable<Booking> bookings, {required String today, int days = 7}) {
  final last = _addDays(today, days);
  if (last == null) return const [];
  final due = [
    for (final b in bookings)
      if (b.status == BookingStatus.accepted && b.date.compareTo(today) >= 0 && b.date.compareTo(last) <= 0) b,
  ]..sort((a, b) {
      final byDay = a.date.compareTo(b.date);
      if (byDay != 0) return byDay;
      final byTime = slotMinutes(a.timeSlot).compareTo(slotMinutes(b.timeSlot));
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
  final days_ = <AgendaDay>[];
  for (final b in due) {
    if (days_.isNotEmpty && days_.last.date == b.date) {
      days_.last.items.add(b);
    } else {
      days_.add(AgendaDay(b.date, [b]));
    }
  }
  return days_;
}

/// Minutes after midnight of a visit slot like `03:00 PM`. A move-in has no hour and comes first
/// in its day; a slot that cannot be read comes last.
int slotMinutes(String slot) {
  if (slot == Booking.moveInSlot) return -1;
  final m = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)$', caseSensitive: false).firstMatch(slot.trim());
  if (m == null) return 24 * 60;
  var hour = int.parse(m[1]!) % 12;
  if (m[3]!.toUpperCase() == 'PM') hour += 12;
  return hour * 60 + int.parse(m[2]!);
}

/// [day] (`yyyy-MM-dd`) moved by [n] days, or null when it is not a day.
String? _addDays(String day, int n) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(day);
  if (m == null) return null;
  final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
  // Noon, so a daylight saving change at midnight cannot move the day.
  final date = DateTime(y, mo, d, 12);
  if (date.month != mo || date.day != d) return null;
  final r = date.add(Duration(days: n));
  String two(int v) => v.toString().padLeft(2, '0');
  return '${r.year.toString().padLeft(4, '0')}-${two(r.month)}-${two(r.day)}';
}
