/// The WhatsApp number of a phone number a landlord typed, as the digits `wa.me` wants (country code
/// first, no `+`), or `null` when WhatsApp cannot be reached on it.
///
/// Landlords write numbers every way: `01012345678`, `010 1234 5678`, `+20 101 234 5678`,
/// `0020101…`, with dashes or brackets, or in Arabic digits (`٠١٠١٢٣٤٥٦٧٨`). Egyptian mobile numbers
/// (`010`, `011`, `012`, `015`) become `20` and the number without its first zero. Landlines and
/// short codes have no WhatsApp and give `null`. A number with another country code is kept as
/// written when it is a plausible international number (8 to 15 digits, not starting with 0).
String? whatsAppNumber(String raw) {
  final text = _asciiDigits(raw).trim();
  if (text.isEmpty) return null;
  final digits = text.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return null;

  if (text.startsWith('+') || text.startsWith('00')) {
    // International: `+` or `00` stands for the exit code.
    final international = text.startsWith('+') ? digits : digits.substring(2);
    return _international(international);
  }
  if (_localMobile.hasMatch(digits)) return '20${digits.substring(1)}';
  // The first zero dropped: `1012345678`.
  if (RegExp(r'^1[0125]\d{8}$').hasMatch(digits)) return '20$digits';
  // The country code without a `+`: `201012345678`.
  if (digits.startsWith('20')) return _international(digits);
  return null;
}

/// The link that opens a WhatsApp chat with the number written in [raw], with [message] typed in for
/// the student to send, or `null` when there is no WhatsApp number (see [whatsAppNumber]).
Uri? whatsAppUri(String raw, {String? message}) {
  final number = whatsAppNumber(raw);
  if (number == null) return null;
  final text = message?.trim();
  return Uri(
    scheme: 'https',
    host: 'wa.me',
    path: number,
    queryParameters: text == null || text.isEmpty ? null : {'text': text},
  );
}

final _localMobile = RegExp(r'^01[0125]\d{8}$');

String? _international(String digits) {
  if (digits.length < 8 || digits.length > 15 || digits.startsWith('0')) return null;
  // Egypt: only mobile numbers have WhatsApp.
  if (digits.startsWith('20') && !RegExp(r'^201[0125]\d{8}$').hasMatch(digits)) return null;
  return digits;
}

/// Arabic-Indic (`٠`-`٩`) and Persian (`۰`-`۹`) digits as `0`-`9`.
String _asciiDigits(String s) {
  final out = StringBuffer();
  for (final c in s.runes) {
    if (c >= 0x0660 && c <= 0x0669) {
      out.writeCharCode(0x30 + c - 0x0660);
    } else if (c >= 0x06F0 && c <= 0x06F9) {
      out.writeCharCode(0x30 + c - 0x06F0);
    } else {
      out.writeCharCode(c);
    }
  }
  return out.toString();
}
