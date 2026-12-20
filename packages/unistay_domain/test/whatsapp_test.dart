import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

void main() {
  group('whatsAppNumber', () {
    test('Egyptian mobile numbers written any way become 20 and the number without its zero', () {
      for (final raw in [
        '01012345678',
        '010 1234 5678',
        '010-1234-5678',
        '(010) 12345678',
        '+201012345678',
        '+20 101 234 5678',
        '00201012345678',
        '201012345678',
        '1012345678',
        '  01012345678  ',
      ]) {
        expect(whatsAppNumber(raw), '201012345678', reason: raw);
      }
    });

    test('all four mobile prefixes are accepted', () {
      for (final prefix in ['010', '011', '012', '015']) {
        expect(whatsAppNumber('${prefix}12345678'), '20${prefix.substring(1)}12345678', reason: prefix);
      }
    });

    test('Arabic and Persian digits are read', () {
      expect(whatsAppNumber('٠١٠١٢٣٤٥٦٧٨'), '201012345678');
      expect(whatsAppNumber('+٢٠ ١٠١٢٣٤٥٦٧٨'), '201012345678');
      expect(whatsAppNumber('۰۱۰۱۲۳۴۵۶۷۸'), '201012345678');
    });

    test('landlines, short codes and rubbish have no WhatsApp', () {
      for (final raw in ['', '   ', 'call me', '0225551234', '+20 2 2555 1234', '16000', '0101234567', '010123456789', '0131234567']) {
        expect(whatsAppNumber(raw), isNull, reason: raw);
      }
    });

    test('another country code is kept when it is a plausible international number', () {
      expect(whatsAppNumber('+966 50 123 4567'), '966501234567');
      expect(whatsAppNumber('00966501234567'), '966501234567');
      expect(whatsAppNumber('+1234'), isNull, reason: 'too short');
      expect(whatsAppNumber('+1234567890123456'), isNull, reason: 'too long');
      expect(whatsAppNumber('+0501234567'), isNull, reason: 'no country code starts with 0');
    });
  });

  group('whatsAppUri', () {
    test('is a wa.me link, with the message encoded', () {
      final uri = whatsAppUri('01012345678', message: 'Hello, I am interested in "Flat & Co" on UniStay.')!;
      expect(uri.scheme, 'https');
      expect(uri.host, 'wa.me');
      expect(uri.path, '/201012345678');
      expect(uri.queryParameters['text'], 'Hello, I am interested in "Flat & Co" on UniStay.');
      expect(uri.toString(), startsWith('https://wa.me/201012345678?text=Hello'));
      expect(uri.toString(), isNot(contains(' ')));
      expect(uri.toString(), contains('%26'), reason: 'the ampersand must not end the text');
    });

    test('has no query without a message, and is null without a WhatsApp number', () {
      expect(whatsAppUri('01012345678').toString(), 'https://wa.me/201012345678');
      expect(whatsAppUri('01012345678', message: '  ').toString(), 'https://wa.me/201012345678');
      expect(whatsAppUri('0225551234'), isNull);
    });

    test('keeps Arabic text in the message', () {
      final uri = whatsAppUri('01012345678', message: 'مرحباً')!;
      expect(uri.queryParameters['text'], 'مرحباً');
    });
  });
}
