/// Formatting helpers matching the prototype's `toLocaleString` output.
library;

import 'package:intl/intl.dart';

String _thousands(int v) {
  final s = v.abs().toString();
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
    out.write(s[i]);
  }
  return '${v < 0 ? '-' : ''}$out';
}

/// `3800` → `3,800`.
String formatNumber(int v) => _thousands(v);

/// `3800` → `EGP 3,800`.
String formatEgp(int v) => 'EGP ${_thousands(v)}';

/// `3800` → `EGP 3.8K` (map price pins).
String formatEgpShort(int v) => 'EGP ${(v / 1000).toStringAsFixed(1)}K';

/// `0.6` → `0.6`, `1.0` → `1`.
String formatKm(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';

/// `4.8` → `4.8`, `5` → `5.0`.
String formatRating(double r) => r.toStringAsFixed(1);

String _two(int v) => v.toString().padLeft(2, '0');

/// Millis → `02:35 PM`. [am] and [pm] are the period words (localized by the app).
String formatTime(int millis, {String am = 'AM', String pm = 'PM'}) {
  final d = DateTime.fromMillisecondsSinceEpoch(millis);
  final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${_two(h12)}:${_two(d.minute)} ${d.hour < 12 ? am : pm}';
}

/// Millis → `11/24/2026` in English. [locale] (`ar`, ...) picks the locale's numerals and order; its date data
/// must be initialized first (`initializeDateFormatting`, called by `bootstrapPlatform`).
String formatDate(int millis, {String? locale}) {
  final d = DateTime.fromMillisecondsSinceEpoch(millis);
  // en_US is built into intl; plain 'en' needs initializeDateFormatting first.
  final pattern = (locale == null || locale.startsWith('en')) ? 'en_US' : locale;
  return DateFormat('M/d/y', pattern).format(d);
}

/// Millis → `November 2026`; [locale] as in [formatDate].
String formatMonthYear(int millis, {String? locale}) {
  final pattern = (locale == null || locale.startsWith('en')) ? 'en_US' : locale;
  return DateFormat.yMMMM(pattern).format(DateTime.fromMillisecondsSinceEpoch(millis));
}

/// Message time: `02:35 PM` when [millis] falls on the same calendar day as [now],
/// otherwise the date (`11/24/2026`).
String formatMessageTime(int millis, {DateTime? now, String am = 'AM', String pm = 'PM', String? locale}) {
  final d = DateTime.fromMillisecondsSinceEpoch(millis);
  final n = now ?? DateTime.now();
  final sameDay = d.year == n.year && d.month == n.month && d.day == n.day;
  return sameDay ? formatTime(millis, am: am, pm: pm) : formatDate(millis, locale: locale);
}

/// DateTime → `2026-11-28` (stored booking dates).
String isoDate(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

/// `2026-11-28` → DateTime (falls back to today).
DateTime parseIsoDate(String s) => DateTime.tryParse(s) ?? DateTime.now();
