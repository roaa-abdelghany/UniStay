import 'package:test/test.dart';
import 'package:unistay_domain/unistay_domain.dart';

void _expectAll(List<String> messages, bool expected) {
  expect([for (final m in messages) if (asksForCashOrDeposit(m) != expected) m], isEmpty,
      reason: expected ? 'these ask for money and were missed' : 'these were flagged by mistake');
}

void main() {
  group('English', () {
    test('a request to pay or hand over cash or a deposit is flagged', () {
      _expectAll(const [
        'Send me the deposit today to hold the room.',
        'Please pay the deposit in cash before the visit.',
        'You need to pay a 2,000 EGP deposit to reserve it',
        'Can you transfer the deposit tonight?',
        'Could you send 1.500 EGP as a deposit?',
        'Bring cash to the viewing',
        'Pay me by Vodafone Cash',
        'Send the money on InstaPay and the flat is yours',
        'The deposit is 3000. Pay it today.',
        'The deposit is 3000, send it now',
        'Put down a deposit and I will hold it',
        'No need to visit, just send the deposit',
        "Don't worry, send the deposit now",
        'I will send you my account, then pay the deposit',
        'You can pay the deposit after we sign the contract',
        'No deposit needed, but bring cash for the first month',
        'Hello!\nTransfer the booking fee first',
      ], true);
    });

    test('a stated demand is flagged', () {
      _expectAll(const [
        'I need a deposit before I show you the flat',
        'We require a 2000 EGP deposit',
        'A deposit of 3000 EGP is required today',
        'The deposit must be paid before the visit',
        'Cash only',
        'We only accept cash.',
        'Deposit first, then the address',
        'You have to pay in advance',
        'I need cash today',
      ], true);
    });

    test('facts about the listing are not flagged', () {
      _expectAll(const [
        'The deposit is listed on the page.',
        'The deposit is on the listing page, please check it',
        'You can see the deposit amount on the page',
        'The deposit is 3000 EGP.',
        'It has a cash machine downstairs',
        'The deposit is refundable when you leave',
        'The rent and the deposit are shown above, send me a message if anything is unclear',
        'Please send me photos of the kitchen. The deposit is fine.',
        'Bring your student ID, the deposit is on the page',
        'I can send more details about the deposit',
        'Can you send me more details about the deposit?',
        'I need to know the deposit',
        'Send me the photos please',
        'Thanks for the information about the deposit',
        'The bank transfer for the deposit is done',
      ], false);
    });

    test('questions about the terms are not flagged', () {
      _expectAll(const [
        'Is the deposit listed on the page?',
        'How much is the deposit?',
        'Is a deposit required?',
        'Do you require a deposit?',
        'Do you take cash?',
        'So what deposit do students pay?',
        'Will you need a deposit?',
      ], false);
    });

    test("the writer's own payment is not flagged", () {
      _expectAll(const [
        'Can I pay the deposit in cash?',
        'Do I need to pay a deposit?',
        'I will pay the deposit tomorrow',
        "I'll bring cash to the visit",
        'I will pay cash first',
        'I want to send the deposit after the visit',
        'I paid the deposit yesterday',
        'Please tell me how to pay the deposit',
        'Where should I send the deposit?',
      ], false);
    });

    test('warnings and waivers are not flagged', () {
      _expectAll(const [
        'No deposit needed',
        'There is no deposit',
        'We don’t take cash',
        "Don't send any deposit before you see the place",
        'Never pay a deposit before visiting.',
        'You do not need to pay a deposit',
        "You don't pay anything until you sign",
        'The deposit is not required',
        'No need to bring cash',
      ], false);
    });
  });

  group('Arabic', () {
    test('a request to pay or hand over cash or a deposit is flagged', () {
      _expectAll(const [
        'ابعت العربون النهارده عشان أحجز لك الأوضة',
        'ابعتلي العربون على فودافون كاش',
        'ادفع التأمين قبل المعاينة',
        'لازم تدفع عربون',
        'ممكن تحول المقدم؟',
        'من فضلك حول مبلغ التأمين اليوم',
        'حَوِّل العربون',
        'يرجى الحضور. أرسل العربون',
        'هات الفلوس كاش',
        'العربون ٥٠٠ جنيه، حوله النهارده',
        'مفيش مشكلة، بس ادفع كاش',
        'لا تقلق ابعت العربون',
        'ابعت deposit دلوقتي',
        'مش محتاج تيجي، حول العربون',
      ], true);
    });

    test('a stated demand is flagged', () {
      _expectAll(const [
        'محتاج عربون ٥٠٠ جنيه لحجز الشقة',
        'مطلوب مقدم',
        'العربون مطلوب قبل المعاينة',
        'يجب دفع مبلغ التأمين',
        'الدفع كاش فقط',
        'كاش بس',
        'العربون الأول وبعدين العنوان',
      ], true);
    });

    test('facts and questions about the terms are not flagged', () {
      _expectAll(const [
        'العربون مكتوب في صفحة الإعلان',
        'هل العربون مكتوب في الصفحة؟',
        'العربون كام؟',
        'كام التأمين؟',
        'هل التأمين مطلوب؟',
        'التأمين شهر واحد',
        'عندي سؤال حول العربون',
        'ابعتلي صور الشقة، العربون واضح',
        'محتاج أعرف العربون',
        'ممكن تبعتلي تفاصيل عن التأمين؟',
      ], false);
    });

    test("the writer's own payment is not flagged", () {
      _expectAll(const [
        'ممكن أدفع العربون كاش؟',
        'لازم ادفع عربون؟',
        'هدفع كاش الأول',
        'أدفع العربون بعد المعاينة',
        'هحول المقدم بكرة',
        'عايز ابعت العربون بعد ما اشوف الشقة',
      ], false);
    });

    test('warnings and waivers are not flagged', () {
      _expectAll(const [
        'مفيش عربون',
        'من غير تأمين',
        'بدون مقدم',
        'لا تدفع أي عربون قبل المعاينة',
        'ما تدفعش عربون قبل ما تشوف الشقة',
        'بلاش تحول فلوس لحد',
        'مش محتاج تدفع عربون',
        'العربون مش مطلوب',
      ], false);
    });
  });

  test('a message without money words is not flagged', () {
    _expectAll(const ['', 'Hello', 'See you at five', 'الشقة متاحة', 'تعالى شوف الشقة'], false);
  });
}
