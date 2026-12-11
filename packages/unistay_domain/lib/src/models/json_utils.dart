/// Lenient readers for Firestore / JSON maps.
library;

double readDouble(Object? v, [double fallback = 0]) =>
    v is num ? v.toDouble() : double.tryParse('$v') ?? fallback;

/// Finite number or `null`; anything else (including strings) reads as `null`.
double? readDoubleOrNull(Object? v) => v is num && v.isFinite ? v.toDouble() : null;

int readInt(Object? v, [int fallback = 0]) =>
    v is num ? v.toInt() : int.tryParse('$v') ?? fallback;

String readString(Object? v, [String fallback = '']) => v == null ? fallback : '$v';

/// Returns [v] only when it is a string, so a wrongly typed field never throws.
String? readStringOrNull(Object? v) => v is String ? v : null;

bool readBool(Object? v, [bool fallback = false]) => v is bool ? v : fallback;

List<String> readStringList(Object? v) =>
    v is Iterable ? v.map((e) => '$e').toList() : <String>[];

/// Latest timestamp accepted: 2100-01-01T00:00:00Z in milliseconds.
const int maxMillis = 4102444800000;

/// Reads a millisecond timestamp. Also accepts Firestore `Timestamp`
/// (anything exposing `millisecondsSinceEpoch`) without depending on Firebase.
/// Missing, non-finite, negative or later than [maxMillis] values read as `0`.
int readMillis(Object? v) {
  Object? raw = v;
  if (v is! num) {
    try {
      final dynamic d = v;
      raw = d?.millisecondsSinceEpoch;
    } catch (_) {
      raw = null;
    }
  }
  if (raw is! num || !raw.isFinite || raw < 0 || raw > maxMillis) return 0;
  return raw.toInt();
}
