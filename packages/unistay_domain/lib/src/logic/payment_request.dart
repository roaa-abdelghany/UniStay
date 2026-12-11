/// Whether a chat message asks the reader for cash or a deposit, in English or Arabic, so that the
/// chat can show a quiet warning under it.
///
/// A money word alone is not enough: the message has to ask for it. Each sentence is judged on its
/// own and counts when it
///
/// * has a verb of paying or handing over with the money as its object ("send me the deposit",
///   "pay it today", "ابعت العربون"), or
/// * states a demand ("I need a deposit", "deposit required", "cash only", "محتاج عربون").
///
/// These do not count: facts about the listing ("the deposit is listed on the page"), questions
/// about terms ("how much is the deposit?", "do you take a deposit?"), the writer's own payment
/// ("can I pay in cash?", "هدفع كاش") and warnings or waivers ("never send cash", "من غير تأمين").
/// A request worded as a question ("can you send the deposit?") does count, but only through a
/// verb. This is a keyword rule: it can miss a request or flag an innocent one.
bool asksForCashOrDeposit(String text) {
  var moneyBefore = false;
  for (final sentence in _normalize(text).split(_sentenceEnd)) {
    if (_asks(sentence, moneyBefore: moneyBefore)) return true;
    moneyBefore = _mentionsMoney.hasMatch(sentence);
  }
  return false;
}

/// [moneyBefore]: the sentence before mentions the money, so "pay it" here points at it.
bool _asks(String sentence, {required bool moneyBefore}) {
  final question = sentence.contains('?') || sentence.contains('؟');
  if (question && _informational.any((p) => p.hasMatch(sentence))) return false;
  // What is negated, and what the writer does themselves, is cut out. The comma left behind keeps
  // the words around it apart.
  var rest = sentence;
  for (final p in _notARequest) {
    rest = rest.replaceAll(p, ' , ');
  }
  // A question asks for money only through a verb: "is a deposit required?" asks about the terms.
  return _requests.any((p) => p.hasMatch(rest)) ||
      (moneyBefore && _pointsBack.any((p) => p.hasMatch(rest))) ||
      (!question && _demands.any((p) => p.hasMatch(rest)));
}

/// Lower case; Arabic without vowel marks and with one spelling of alef, ya and ta marbuta.
String _normalize(String text) => text
    .toLowerCase()
    .replaceAll('’', "'")
    .replaceAll(RegExp(r'[ً-ٰٟـ]'), '')
    // Written with a hamza these mean "I pay", "I send"; without it they ask the reader to.
    .replaceAll(RegExp('أ(?=(?:دفع|حول|بعت|جيب)$_arEnd)'), 'سا')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه');

final _sentenceEnd = RegExp(r'(?<=[.!?؟;؛])\s+|[\r\n]+');

// English.

const _enTerm = r'\b(?:deposits?|cash|down[ -]?payments?|advance payments?|'
    r'(?:booking|reservation|holding) fees?|instapay|western union)\b';
const _enMoney = '(?:$_enTerm' r'|\bmoney\b)';
const _enVerb = r'\b(?:pay|send|(?<!bank )transfer|wire|bring|give|leave|put down|hand over|hand in|'
    r'deposit(?= (?:it|the money|the amount)\b))\b';

/// One word, with the decimals of an amount.
const _enWord = r"[\w']+(?:[.,]\d+)*";

// Arabic (normalized spelling).

const _arStart = r'(?<![ء-ي])';
const _arEnd = r'(?![ء-ي])';

/// "and" or "so" written onto the next word.
const _arJoin = '(?:[وف])?';
const _arArticle = '(?:[بكل])?(?:ال|لل)?';

const _arTerm = '$_arStart$_arJoin$_arArticle'
    '(?:(?:عربون|تامين|ديبوزيت|ديبوزت|كاش|نقدا|نقديه|نقدي|وديعه|انستا ?باي)(?:ا|ي|ك|ه|ين)?'
    '|مقدم(?:ا|ك)?|دفعه مقدمه)$_arEnd';
const _arMoney = '(?:$_arTerm|$_arStart$_arJoin$_arArticle(?:فلوس|مبلغ)(?:ي|ك)?$_arEnd)';

/// Pay, send, bring: said to the reader.
const _arVerbStem = '(?:ادفع|تدفع|هتدفع|سدد|تسدد|تحول|هتحول|ابعت|تبعت|هتبعت|ابعث|تبعث|ارسل|ترسل|'
    'هات|تجيب|هتجيب|جيب|اديني)';
const _arVerb = '(?:$_arStart$_arJoin$_arVerbStem(?:ي|و|وا|لي|يلي|ها|ه|هولي|هالي)?$_arEnd'
    // "حول" also means "about": it asks for a transfer only at the start or with "to me".
    '|(?:^\\s*|[,،]\\s*|(?:لو سمحت|من فضلك|برجاء|ياريت|يا ريت) )$_arJoinحول$_arEnd'
    '|$_arStart$_arJoin(?:حولي|حوللي|حول لي|حوله|حولهولي)$_arEnd'
    '|$_arStart$_arJoin(?:ممكن|يمكنك|رجاء|برجاء) (?:تحويل|دفع|ارسال)$_arEnd)';

const _arWord = r'[^\s.,،!?؟;؛:]+';

/// A word that may sit between a verb and its money without changing what is asked for.
const _object = '(?:(?!(?:about|details?|info|information|photos?|pictures?|message|question)\\b)$_enWord'
    '|(?!(?:عن|تفاصيل|صور|صوره|رساله|سؤال|بخصوص)$_arEnd)'
    r'[ء-ي0-9٠-٩]+)';

/// A verb whose object stands for money already mentioned: "pay it", "حوله".
const _enPointing = '$_enVerb\\s+(?:it|them|the money|the amount)\\b';
const _arPointing = '$_arStart$_arJoin'
    '(?:ادفع|تدفع|حول|تحول|ابعت|تبعت|ارسل|ترسل|هات|تجيب)(?:ه|ها|هولي|هالي)$_arEnd';

final _mentionsMoney = RegExp('$_enTerm|$_arTerm');
final _pointsBack = [RegExp(_enPointing), RegExp(_arPointing)];

final _requests = [
  // The verb, then the money: "send me 500 as a deposit".
  RegExp('(?:$_enVerb|$_arVerb)(?:\\s+$_object){0,5}?\\s+(?:$_enMoney|$_arMoney)'),
  // The money, then the verb pointing back at it: "the deposit is 500, pay it today".
  RegExp('$_enTerm.*?$_enPointing'),
  RegExp('$_arTerm.*?$_arPointing'),
];

final _demands = [
  RegExp(r'\b(?:need|needs|require|requires|want|wants)\s+'
      r'(?:(?:a|an|the|your|some|egp|le|of|for|me|\d+(?:[.,]\d+)*)\s+){0,4}' '$_enMoney'),
  RegExp('$_enTerm(?:\\s+$_enWord){0,4}?\\s+(?:required|needed|'
      r'(?:must|has to|have to|needs to|should) be (?:paid|sent|transferred))\b'),
  RegExp(r'\b(?:cash only|only cash|only (?:take|accept) cash)\b'),
  RegExp('$_enTerm(?:\\s+$_enWord){0,2}?\\s+(?:first|in advance|up ?front)\\b'),
  RegExp(r'\bpay(?:ment)?\b' '(?:\\s+$_enWord){0,4}?\\s+(?:in advance|up ?front)\\b'),
  // "محتاج عربون", "يجب دفع مبلغ التأمين"
  RegExp('$_arStart$_arJoin(?:محتاج|محتاجه|محتاجين|عايز|عايزه|عاوز|عاوزه|اريد|نريد|مطلوب|لازم|يلزم|يجب|'
      'برجاء|الرجاء|ضروري)'
      '(?:\\s+(?:منك|مني|منكم|كمان|بس|دفع|تحويل|سداد|ارسال|مبلغ|قيمه|جنيه|[0-9٠-٩]+))*\\s+$_arMoney'),
  // "العربون مطلوب"
  RegExp('$_arTerm(?:\\s+$_arWord){0,3}?\\s+$_arJoin(?:مطلوب|لازم|ضروري)$_arEnd'),
  RegExp('$_arStart$_arJoin(?:كاش|نقدا|نقدي) (?:فقط|بس)$_arEnd'),
  RegExp('$_arTerm\\s+(?:الاول|اولا|مقدما)$_arEnd'),
];

/// Questions about the terms rather than requests.
final _informational = [
  RegExp(r'^\W*(?:(?:so|and|but|ok|okay|hi|hello|hey)\W+)*'
      r'(?:how|what|which|why|is|are|was|were|does|do|did|has|have|am)\b'),
  RegExp(r'^[^ء-ي]*(?:(?:طيب|بس|و|مرحبا|اهلا|السلام عليكم)[\s,،]+)*'
      '(?:كام|بكام|ازاي|كيف|ايه|ما|هل(?! (?:يمكنك|ممكن|تقدر|تستطيع))|فين|متي|امتي|ليه|في|فيه)$_arEnd'),
  RegExp('$_arStart(?:كام|بكام)$_arEnd'),
];

const _enNegator = r"\b(?:no|not|never|without|don'?t|doesn'?t|won'?t|can'?t|cannot|needn'?t|isn'?t|"
    r"aren'?t|shouldn'?t|mustn'?t)\b";
const _arNegator = '$_arStart$_arJoin'
    '(?:مش|ما|لا|بدون|من غير|مفيش|مافيش|لا يوجد|ليس هناك|ليس|بلاش|اوعي|اياك)$_arEnd';

final _notARequest = [
  // "never pay a deposit", "no cash needed"
  RegExp('$_enNegator'
      r'(?:\s+(?:a|an|any|the|need|needs|to|have|you|we|i|accept|take|ask|asked|for|require|want|be|'
      r'anyone|them|him|her|me|us|my|your|extra|ever|pay|send|bring|there|is|upfront)\b){0,4}?'
      '\\s+(?:$_enVerb|$_enMoney)'
      '(?:(?:\\s+(?:me|us|him|her|them|anyone|any|a|an|the|your|my|in)\\b)*\\s+$_enMoney)?'
      r'(?:\s+(?:is\s+)?(?:required|needed|necessary)\b)?'),
  // "the deposit is not required"
  RegExp('$_enTerm(?:\\s+$_enWord){0,3}?\\s+(?:not|isn\'?t|never)\\s+(?:be\\s+)?(?:required|needed|necessary)\\b'),
  // "I will pay the deposit", "can I send it?": the writer's own payment, to the end of that clause.
  RegExp(r"\b(?:i|we)(?:'ll|'d|'m|'ve)?"
      r'(?:\s+(?:will|can|could|would|should|must|shall|may|might|have|need|want|am|are|going|gonna|wanna|'
      r'required|supposed|like|to|already|also|just|then|only|first)\b)*?'
      '\\s+$_enVerb(?:\\s+(?!(?:and|then|but|you|please)\\b)$_enWord)*'),
  RegExp('\\b(?:let me|let us|me to|us to|how to)\\s+$_enVerb(?:\\s+(?!(?:and|then|but|you|please)\\b)$_enWord)*'),
  // "من غير تأمين", "لا تدفع عربون"
  RegExp('$_arNegator'
      '(?:\\s+(?:يوجد|محتاج|محتاجين|لازم|يجب|مطلوب|عايز|عاوز|ان|انك|اي|هناك|فيه|في|دفع|تحويل|ارسال|تدفع|'
      'تحول|تبعت|ترسل|نقبل|بنقبل|بناخد|ناخد|هناخد)$_arEnd)*?'
      '\\s+(?:$_arVerb|$_arMoney|(?:دفع|تحويل|ارسال)$_arEnd)'
      '(?:(?:\\s+اي)?\\s+$_arMoney)?(?:\\s+(?:مطلوب|لازم)$_arEnd)?'),
  // "العربون مش مطلوب"
  RegExp('$_arTerm(?:\\s+$_arWord){0,2}?\\s+(?:مش|غير|ليس)\\s+(?:مطلوب|لازم|ضروري)$_arEnd'),
  // "ممكن ادفع كاش", "لازم ابعت العربون": the writer's own payment.
  RegExp('$_arStart$_arJoin(?:ممكن|اقدر|يمكنني|عايز|عايزه|عاوز|عاوزه|محتاج|محتاجه|لازم|حابب|حابه|اريد|'
      'هدفع|هحول|هبعت|هجيب|سادفع|ساحول|سارسل|سابعت)'
      '(?:(?<=هدفع|هحول|هبعت|هجيب|سادفع|ساحول|سارسل|سابعت)'
      '|\\s+(?:ان\\s+)?(?:ادفع|احول|ابعت|ارسل|اجيب|ابعث|اسدد)$_arEnd)'
      '(?:\\s+(?!(?:بس|لكن|انت|انتي)$_arEnd|و)$_arWord)*'),
];
