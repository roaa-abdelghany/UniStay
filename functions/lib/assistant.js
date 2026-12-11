'use strict';

// The UniStay assistant: a rule-based chat bot that runs entirely in Cloud Functions. No AI
// provider, no API key. It reads what the student typed (English or Arabic), either searches the
// listings or answers an app question. Of the student it is given only their campus, which a
// "nearest" without a university is measured from, as in the apps.
//
// The apps read a typed search the same way (parseSearch in
// packages/unistay_domain/lib/src/logic/search_parser.dart). Change the word tables and the price
// rules in both: packages/unistay_domain/test/fixtures/search_cases.json is checked on both sides.

const { foldText } = require('./text');
const { CAMPUSES, distanceFor, walkingMinutes } = require('./campus');

const LANGS = ['en', 'ar'];
const MAX_MESSAGE = 300;
const MAX_RESULTS = 5;

// ---------------------------------------------------------------- reading the message

/** The shared spelling (lib/text.js), without thousands separators or repeated spaces. */
function normalize(text) {
  return foldText(text)
    .replace(/(\d)[,\u066C](?=\d{3}\b)/g, '$1')
    .replace(/\s+/g, ' ')
    .trim();
}

const escape = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

const WORD_CHARACTER = /[\p{L}\p{N}]/u;

// Where the terms appear, as `{ start, end }`. Latin terms match whole words (with an optional
// plural s). Arabic terms may carry attached prefixes (و, ب, ال), so they match inside a word
// unless the term is short; the span then covers the whole word.
function spans(text, terms) {
  const found = [];
  for (const term of terms) {
    const t = normalize(term);
    if (/^[\x20-\x7e]+$/.test(t)) {
      for (const m of text.matchAll(new RegExp(`(^|[^a-z0-9])${escape(t)}s?(?=$|[^a-z0-9])`, 'g'))) {
        found.push({ start: m.index + m[1].length, end: m.index + m[0].length });
      }
    } else if (t.length > 3) {
      for (let at = text.indexOf(t); at >= 0; at = text.indexOf(t, at + t.length)) {
        let start = at;
        let end = at + t.length;
        while (start > 0 && WORD_CHARACTER.test(text[start - 1])) start -= 1;
        while (end < text.length && WORD_CHARACTER.test(text[end])) end += 1;
        found.push({ start, end });
      }
    } else {
      const short = new RegExp(`(^|\\s)(?:و|ال|ب|وال)?${escape(t)}(?=$|\\s|[؟?!.،,])`, 'g');
      for (const m of text.matchAll(short)) found.push({ start: m.index + m[1].length, end: m.index + m[0].length });
    }
  }
  return found;
}

const has = (text, terms) => spans(text, terms).length > 0;

const firstMatch = (text, table) => table.find(([, terms]) => has(text, terms))?.[0] ?? null;

// Before a thing, these say it is not wanted; one small word may stand between ("without a",
// "not in", "non-").
const NEGATOR = /(^|[^\p{L}\p{N}])(?:و)?(?:without|not|non|no|بدون|من غير|غير|مش|بلا)(?:\s+(?:a|an|any|the|in|at|near|في))?[\s-]+$/u;
// Between a thing ruled out and the next one, these rule that one out as well.
const ALSO_NOT = /^\s*(?:or|nor|او|ولا)(?:\s+(?:a|an|any|the|in|at|near|في))?\s+$/;

/** The parts of `text` that rule one of `terms` out, each from its negating word to the thing's end. */
function ruledOut(text, terms) {
  const out = [];
  for (const span of spans(text, terms).sort((a, b) => a.start - b.start)) {
    const negator = text.slice(0, span.start).match(NEGATOR);
    const last = out[out.length - 1];
    if (negator) out.push({ start: negator.index + negator[1].length, end: span.end });
    else if (last && span.start >= last.end && ALSO_NOT.test(text.slice(last.end, span.start))) {
      out.push({ start: last.end, end: span.end });
    }
  }
  return out;
}

/** Whether one of `terms` is asked for: it appears outside what is `excluded`. */
const wants = (text, terms, excluded) =>
  spans(text, terms).some((s) => !excluded.some((x) => s.start < x.end && s.end > x.start));

const firstWanted = (text, table, excluded) => table.find(([, terms]) => wants(text, terms, excluded))?.[0] ?? null;

// Order matters: "MSA University, October" before the plain "October" university.
const UNIVERSITIES = [
  ['MSA University, October', ['msa', 'العلوم الحديثه', 'ام اس ايه']],
  ['Ain Shams University', ['ain shams', 'asu', 'عين شمس']],
  ['Cairo University, Giza', ['cairo university', 'cairo uni', 'cu', 'جامعه القاهره']],
  ['6th of October University', ['6th of october', 'o6u', 'october university', 'جامعه 6 اكتوبر', 'جامعه اكتوبر', 'السادس من اكتوبر']],
];

const TYPES = [
  ['Private Room', ['private room', 'single room', 'غرفه خاصه', 'غرفه سنجل', 'اوضه خاصه', 'غرفه لوحدي']],
  ['Shared Room', ['shared', 'sharing', 'مشترك', 'مشتركه']],
  ['Apartment', ['apartment', 'flat', 'studio', 'شقه', 'شقق', 'استوديو']],
  ['Bed', ['bed', 'سرير']],
];

const GENDERS = [
  ['Female', ['female', 'girl', 'women', 'woman', 'ladies', 'بنات', 'طالبات', 'سيدات']],
  ['Male', ['male', 'boy', 'men', 'man', 'guys', 'ولاد', 'اولاد', 'شباب', 'ذكور']],
];

const AMENITIES = [
  ['Wi-Fi', ['wifi', 'wi-fi', 'internet', 'واي فاي', 'انترنت', 'نت']],
  ['Air Conditioning', ['ac', 'a/c', 'air conditioning', 'air conditioner', 'تكييف', 'مكيف']],
  ['Washing Machine', ['washer', 'washing machine', 'laundry', 'غساله']],
  ['Private Bathroom', ['private bathroom', 'private bath', 'حمام خاص']],
  ['Constant Electricity', ['constant electricity', '24/7 power', 'كهرباء مستمره']],
  ['Security', ['security', 'guard', 'امن', 'حراسه']],
  ['Parking', ['parking', 'garage', 'جراج', 'موقف عربيات']],
  ['Furnished', ['furnished', 'مفروش', 'مفروشه']],
];

// Arabic names of areas; an area that appears as written in the listings is matched directly.
const AREA_ALIASES = {
  dokki: ['الدقي', 'دقي'],
  'nasr city': ['مدينه نصر'],
  heliopolis: ['مصر الجديده', 'هليوبوليس'],
  maadi: ['المعادي', 'معادي'],
  'sheikh zayed': ['الشيخ زايد', 'زايد'],
  abbasiya: ['العباسيه', 'عباسيه'],
  mohandessin: ['المهندسين'],
  'new cairo': ['القاهره الجديده', 'التجمع'],
  'al-hosary': ['الحصري', 'hosary'],
  '2nd district': ['الحي الثاني'],
  'giza square': ['ميدان الجيزه'],
};

const SORTS = [
  ['price', ['cheap', 'cheapest', 'affordable', 'lowest price', 'رخيص', 'رخيصه', 'ارخص', 'اقتصادي']],
  ['distance', ['near', 'nearest', 'close', 'closest', 'walking', 'قريب', 'قريبه', 'اقرب', 'جنب']],
  ['rating', ['best', 'top rated', 'highest rated', 'احسن', 'افضل', 'اعلي تقييم']],
];

const SEARCH_WORDS = ['room', 'apartment', 'flat', 'listing', 'place', 'stay', 'housing', 'accommodation',
  'find', 'search', 'looking for', 'سكن', 'غرفه', 'اوضه', 'شقه', 'مكان', 'عايز', 'محتاج', 'ابحث', 'دور'];

const amount = (digits, k) => {
  const n = Math.round(Number(digits) * (k ? 1000 : 1));
  return n >= 500 && n <= 100000 ? n : null;
};

const NUMBER = '(\\d+(?:\\.\\d+)?)\\s*(k\\b|الاف|الف)?';
const CURRENCY = '(?:egp|le|l\\.e\\.?|pounds?|جنيه|ج\\.م)';
// "Not more than" is a ceiling and "not less than" a floor, so neither pattern reads the words after
// a "no" or "not" as its own.
const NOT_NEGATED = '(?<!\\bno )(?<!\\bnot )(?<!مش )';

/** `{ minRent, maxRent }` read from phrases such as "under 3000", "4k" or "بين ٢٠٠٠ و ٣٠٠٠". */
function priceRange(text) {
  const between = text.match(new RegExp(`(?:between|from|بين|من)\\s*${NUMBER}\\s*(?:and|to|-|و|الي|ل)\\s*${NUMBER}`));
  if (between) {
    const a = amount(between[1], between[2] || between[4]);
    const b = amount(between[3], between[4]);
    if (a && b) return { minRent: Math.min(a, b), maxRent: Math.max(a, b) };
  }
  const over = text.match(new RegExp(
    `${NOT_NEGATED}(?:over|above|more than|at least|no less than|not less than|not under|not below|اكتر من|اكثر من|فوق|مش اقل من)\\s*(?:${CURRENCY})?\\s*${NUMBER}`,
  ));
  const under = text.match(new RegExp(
    `${NOT_NEGATED}(?:under|below|less than|max(?:imum)?|up to|cheaper than|within|budget(?: is| of)?|no more than|not more than|not over|not above|اقل من|تحت|حد اقصي|ميزانيتي|ميزانيه|بحدود|في حدود|لحد|مش اكتر من|مش اكثر من)\\s*(?:${CURRENCY})?\\s*${NUMBER}`,
  ));
  const bare = text.match(new RegExp(`${NUMBER}\\s*${CURRENCY}`)) || text.match(/(\d+(?:\.\d+)?)\s*(k)\b/)
    || text.match(/(?:^|\s)(\d{4,5})(?:$|\s|[?!.])/);
  const minRent = over ? amount(over[1], over[2]) : null;
  let maxRent = under ? amount(under[1], under[2]) : null;
  if (!minRent && !maxRent && bare) maxRent = amount(bare[1], bare[2]);
  return { minRent, maxRent };
}

// Words that may come before a walking time and belong to it.
const WALK_LEAD = '(?:(?<![a-z])(?:within|under|less than|up to|max(?:imum)?(?: of)?|about|around|only|no more than|not more than|not over|a)\\s+)*';
const WALK_LEAD_ARABIC = '(?:(?:و)?(?:علي بعد|علي مسافه|مسافه|في حدود|بحدود|حوالي|اقل من|مش اكتر من|مش اكثر من|لحد|خلال)\\s+)*';
const MINUTES = '(\\d{1,3})(?:\\s*-\\s*|\\s*)(?:minutes?|mins?)';
const MINUTES_ARABIC = '(\\d{1,3})\\s*(?:دقيقه|دقايق|دقائق)';
const ON_FOOT_ARABIC = '(?:(?:مشيا|مشي|سيرا|سير|ماشي)(?:\\s+علي\\s+(?:الاقدام|رجليك|رجلي|الرجل))?|علي\\s+(?:الاقدام|رجليك|رجلي|الرجل)|بالرجل)';
const WALK_MINUTES_MAX = 120;

// "10 minutes walk", "a 10-min walk", "walking distance of 10 minutes", "١٠ دقايق مشي" and
// "مشي ١٠ دقايق". One group of the four holds the number.
const WALKING_TIME = new RegExp([
  `${WALK_LEAD}(?<!\\d)${MINUTES}(?:'s|’s|'|’)?(?:\\s*-\\s*|\\s+)(?:away\\s+)?(?:walk(?:ing)?(?:\\s+distance)?|on foot)(?![a-z])(?:\\s+away(?![a-z]))?`,
  `${WALK_LEAD}(?<![a-z])walk(?:ing)?(?:\\s+distance)?(?:\\s+(?:of|is))?\\s*:?\\s+${WALK_LEAD}${MINUTES}(?![a-z])`,
  `${WALK_LEAD_ARABIC}(?<!\\d)${MINUTES_ARABIC}\\s+${ON_FOOT_ARABIC}(?![\\p{L}\\p{N}])`,
  `${WALK_LEAD_ARABIC}(?<![\\p{L}\\p{N}])(?:و)?${ON_FOOT_ARABIC}\\s+(?:(?:لمده|حوالي)\\s+)?${MINUTES_ARABIC}(?![\\p{L}\\p{N}])`,
].join('|'), 'gu');

/** The walking time asked for in `text` as `{ minutes, start, end }`, or null. */
function walkingTime(text) {
  for (const m of text.matchAll(WALKING_TIME)) {
    const minutes = Number(m[1] || m[2] || m[3] || m[4]);
    if (minutes >= 1 && minutes <= WALK_MINUTES_MAX) {
      return { minutes, start: m.index, end: m.index + m[0].length };
    }
  }
  return null;
}

// App questions. The first topic whose words appear wins, so narrow topics come first.
const TOPICS = [
  ['account', ['delete my account', 'delete account', 'password', 'forgot', 'sign in problem', 'حذف الحساب', 'امسح حسابي', 'كلمه السر', 'الباسورد']],
  ['safety', ['scam', 'safe', 'safety', 'fraud', 'fake', 'cheated', 'نصب', 'احتيال', 'امان', 'مضمون']],
  ['payment', ['pay', 'payment', 'deposit', 'money', 'cash', 'fee', 'دفع', 'ادفع', 'عربون', 'تامين', 'فلوس', 'رسوم']],
  ['cancel', ['cancel', 'reschedule', 'change the date', 'الغاء', 'الغي', 'تغيير الموعد', 'تاجيل']],
  ['verify', ['verify', 'verification', 'verified', 'badge', 'confirm email', 'توثيق', 'تفعيل', 'تاكيد الايميل', 'موثق']],
  ['report', ['report', 'complain', 'بلاغ', 'ابلغ', 'شكوي']],
  ['block', ['block', 'حظر', 'بلوك']],
  ['booking', ['book', 'booking', 'visit', 'schedule', 'reserve', 'احجز', 'حجز', 'زياره', 'معاينه']],
  ['message', ['message', 'chat', 'contact', 'call', 'landlord', 'رساله', 'اتواصل', 'اكلم', 'المالك', 'صاحب السكن']],
  ['save', ['save', 'saved', 'favorite', 'favourite', 'compare', 'حفظ', 'احفظ', 'المحفوظات', 'مقارنه', 'قارن']],
  ['recommend', ['recommend', 'recommendation', 'suggest', 'why am i seeing', 'ترشيح', 'توصيات', 'اقترح']],
  ['settings', ['language', 'arabic', 'english', 'dark mode', 'notification', 'لغه', 'عربي', 'الوضع الداكن', 'اشعارات']],
];

const GREETINGS = ['hi', 'hello', 'hey', 'good morning', 'good evening', 'السلام عليكم', 'سلام', 'اهلا', 'مرحبا', 'ازيك', 'صباح الخير', 'مساء الخير'];
const THANKS = ['thanks', 'thank you', 'شكرا', 'متشكر', 'تسلم'];

/**
 * What the message asks for: `{ intent, filters, topic }`.
 * intent is `greeting`, `thanks`, `help`, `search` or `unknown`.
 */
function understand(message, areas = []) {
  const text = normalize(message);
  // What the message rules out ("no parking", "بدون تكييف") is not selected.
  const excluded = ruledOut(text, [
    ...[UNIVERSITIES, TYPES, GENDERS, AMENITIES, SORTS].flatMap((table) => table.flatMap(([, terms]) => terms)),
    ...areas.flatMap(areaTerms),
  ]);
  const walk = walkingTime(text);
  // The minutes are not a price, and the words before them ("under 10 minutes") bound no rent.
  const priced = walk ? text.slice(0, walk.start) + '|'.repeat(walk.end - walk.start) + text.slice(walk.end) : text;
  const filters = {
    university: firstWanted(text, UNIVERSITIES, excluded),
    type: firstWanted(text, TYPES, excluded),
    gender: firstWanted(text, GENDERS, excluded),
    amenities: AMENITIES.filter(([, terms]) => wants(text, terms, excluded)).map(([id]) => id),
    area: findArea(text, areas, excluded),
    sort: firstWanted(text, SORTS, excluded),
    ...priceRange(priced),
    walkMinutes: walk ? walk.minutes : null,
  };
  const concrete = Boolean(filters.university || filters.type || filters.gender || filters.area
    || filters.amenities.length || filters.minRent || filters.maxRent || filters.walkMinutes);
  const topic = firstMatch(text, TOPICS);

  if (topic && !concrete) return { intent: 'help', topic, filters };
  if (concrete || filters.sort || has(text, SEARCH_WORDS)) return { intent: 'search', topic: null, filters };
  if (has(text, THANKS)) return { intent: 'thanks', topic: null, filters };
  if (has(text, GREETINGS)) return { intent: 'greeting', topic: null, filters };
  return { intent: 'unknown', topic: null, filters };
}

/** The words that name `area`, an Arabic name counting for its English one. */
function areaTerms(area) {
  const key = normalize(area);
  return key.length < 3 ? [] : [key, ...(AREA_ALIASES[key] || [])];
}

/** The listing area asked for in the message, as the listings spell it. */
function findArea(text, areas, excluded) {
  return areas.find((area) => wants(text, areaTerms(area), excluded)) ?? null;
}

// ---------------------------------------------------------------- searching

/**
 * The one campus distances are measured from, or null when each listing's is from its own: the
 * university named with a walking time; for a "nearest" with no university, `homeCampus`, the
 * student's own (FilterState.measuredFrom in the apps).
 */
function measureCampus(filters, homeCampus) {
  if (filters.university) return filters.walkMinutes ? filters.university : null;
  return filters.sort === 'distance' && Object.hasOwn(CAMPUSES, homeCampus ?? '') ? homeCampus : null;
}

/** Whether the nearest are asked for with no campus to compare them from. */
const comparesOwn = (filters, campus) => filters.sort === 'distance' && !filters.university && !campus;

/**
 * Km from `campus` to the listing, whichever university it is listed for (its stored distance for
 * its own campus, otherwise from its pin), or from its own campus when `campus` is null. Null when
 * it cannot be known.
 */
function kmFrom(l, campus) {
  if (campus && campus !== l.university) return distanceFor(campus, l.lat, l.lng);
  return typeof l.distanceKm === 'number' ? l.distanceKm : null;
}

/** The listings that satisfy `filters`, best first, with distances from `campus` (measureCampus). */
function search(listings, filters, campus = measureCampus(filters, null)) {
  const wanted = listings.filter((l) => {
    if (l.availability === 'Fully Booked') return false;
    // "10 minutes walk from" a university asks for a distance, not for its listings.
    if (filters.walkMinutes) {
      const km = kmFrom(l, campus);
      if (km === null || walkingMinutes(km) > filters.walkMinutes) return false;
    } else if (filters.university && l.university !== filters.university) return false;
    if (filters.type && l.type !== filters.type) return false;
    if (filters.gender && l.gender !== 'Any' && l.gender !== filters.gender) return false;
    if (filters.area && normalize(l.area) !== normalize(filters.area)) return false;
    if (filters.maxRent && !(l.monthlyRent <= filters.maxRent)) return false;
    if (filters.minRent && !(l.monthlyRent >= filters.minRent)) return false;
    return (filters.amenities || []).every((a) => (a === 'Furnished' ? l.furnished === true : (l.amenities || []).includes(a)));
  });
  const rating = (l) => ((l.rating || 0) * (l.reviewCount || 0) + 3.5 * 3) / ((l.reviewCount || 0) + 3);
  const distance = (l) => kmFrom(l, campus) ?? Infinity;
  const order = {
    price: (a, b) => a.monthlyRent - b.monthlyRent,
    distance: (a, b) => distance(a) - distance(b),
    rating: (a, b) => rating(b) - rating(a),
  };
  const by = order[filters.sort] || ((a, b) => rating(b) - rating(a) || a.monthlyRent - b.monthlyRent);
  return wanted.sort((a, b) => by(a, b) || String(a.id).localeCompare(String(b.id)));
}

// Only what a listing card shows. Landlord names and phone numbers never leave through the bot.
// `distanceKm` is from `distanceFrom` when a campus is named there, otherwise from the listing's own.
// With `nameOwn` that own campus is named too, where distances of different campuses stand together.
const card = (l, campus, nameOwn) => ({
  id: String(l.id),
  title: String(l.title || ''),
  area: String(l.area || ''),
  university: String(l.university || ''),
  monthlyRent: Number(l.monthlyRent) || 0,
  type: String(l.type || ''),
  rating: Number(l.rating) || 0,
  reviewCount: Number(l.reviewCount) || 0,
  distanceKm: kmFrom(l, campus),
  distanceFrom: campus || (nameOwn ? String(l.university || '') : ''),
  photo: Array.isArray(l.photos) && typeof l.photos[0] === 'string' ? l.photos[0] : '',
  // The day an administrator inspected it ('' when not). The note stays on the listing's page.
  inspectedOn: typeof l.inspection?.date === 'string' ? l.inspection.date : '',
});

// ---------------------------------------------------------------- answering

/** A number of minutes in Arabic, whose noun follows the number. */
function minutesAr(n) {
  if (n === 1) return 'دقيقة واحدة';
  if (n === 2) return 'دقيقتين';
  return `${n} ${n % 100 >= 3 && n % 100 <= 10 ? 'دقائق' : 'دقيقة'}`;
}

const TEXT = {
  en: {
    greeting: 'Hi! I can find student housing for you or answer questions about the app. What are you looking for?',
    thanks: 'You are welcome. Anything else?',
    unknown: 'I did not understand that. Tell me a budget, university, area or room type, or ask how something in the app works.',
    found: (n, c) => (n === 1 ? `I found 1 place${c}.` : `I found ${n} places${c}.${n > MAX_RESULTS ? ` Here are the best ${MAX_RESULTS}.` : ''}`),
    relaxed: (c) => `Nothing has all of those facilities. These match the rest${c}.`,
    nothing: (c) => `Nothing matches${c}. Try a higher budget or fewer conditions.`,
    under: (v) => `under EGP ${v}`,
    over: (v) => `over EGP ${v}`,
    near: (v) => `near ${v}`,
    walk: (n, v) => `within about ${n} min walk of ${v || 'their university'}`,
    nearestTo: (v) => `nearest to ${v}`,
    ownDistances: 'each distance is from that listing’s own university',
    in: (v) => `in ${v}`,
    gender: { Female: 'for female students', Male: 'for male students' },
    type: { Apartment: 'apartments', 'Private Room': 'private rooms', 'Shared Room': 'shared rooms', Bed: 'beds' },
    suggestions: ['Rooms under 3000 near Cairo University', 'Apartment for girls with Wi-Fi', 'How do I book a visit?', 'Is it safe to pay a deposit?'],
    help: {
      booking: 'Open a listing and tap Book / Visit. Choose a visit time or a move-in date, then send. You need a verified email. Follow it under Profile, My Bookings & Visits.',
      cancel: 'Go to Profile, My Bookings & Visits. Each upcoming request has Reschedule and Cancel. A rescheduled request waits for the landlord again.',
      verify: 'To verify your email, enter the 6-digit code sent after sign up, or open the verification link and tap "I have verified". A listed university address also earns the Verified Student badge. To verify your identity, send your documents from Profile, Verification.',
      message: 'Open a listing and tap Message. Replies appear in the Messages tab.',
      save: 'Tap the heart on a listing to save it. Saved places are in the Saved tab, where you can compare up to three.',
      report: 'On a listing, tap the flag to report it. To report a chat message, long-press a message you received.',
      block: 'Open the chat and tap the block icon. The person can no longer send you messages or accept new requests from you.',
      payment: 'UniStay does not take payments. Do not send a deposit before you have seen the place and signed an agreement, and ask for a receipt.',
      safety: 'Visit before paying, check that the person can rent the place, never send money to hold a room, and report anything suspicious with the flag on the listing.',
      account: 'Use "Forgot password?" on the sign-in screen to reset it. To delete your account, open Profile and choose Delete account.',
      recommend: 'Recommendations learn on your device from your budget, university, saved places, viewed places, booking requests and searches.',
      settings: 'Change language and dark mode from Profile. Push notifications are there too.',
    },
  },
  ar: {
    greeting: 'أهلاً! أستطيع البحث لك عن سكن طلابي أو الإجابة عن أسئلة التطبيق. عمّ تبحث؟',
    thanks: 'على الرحب والسعة. هل تحتاج شيئاً آخر؟',
    unknown: 'لم أفهم ذلك. اذكر الميزانية أو الجامعة أو المنطقة أو نوع السكن، أو اسأل عن طريقة استخدام التطبيق.',
    found: (n, c) => (n === 1 ? `وجدت مكاناً واحداً${c}.` : `وجدت ${n} أماكن${c}.${n > MAX_RESULTS ? ` هذه أفضل ${MAX_RESULTS}.` : ''}`),
    relaxed: (c) => `لا يوجد مكان به كل هذه المرافق. هذه تطابق بقية الشروط${c}.`,
    nothing: (c) => `لا يوجد ما يطابق${c}. جرّب ميزانية أعلى أو شروطاً أقل.`,
    under: (v) => `بأقل من ${v} جنيه`,
    over: (v) => `بأكثر من ${v} جنيه`,
    near: (v) => `قرب ${v}`,
    walk: (n, v) => `على بعد حوالي ${minutesAr(n)} مشياً من ${v || 'جامعة السكن'}`,
    nearestTo: (v) => `الأقرب إلى ${v}`,
    ownDistances: 'المسافة محسوبة من جامعة كل سكن',
    in: (v) => `في ${v}`,
    gender: { Female: 'للطالبات', Male: 'للطلاب' },
    type: { Apartment: 'شقق', 'Private Room': 'غرف خاصة', 'Shared Room': 'غرف مشتركة', Bed: 'أسرّة' },
    suggestions: ['غرفة أقل من 3000 قرب جامعة القاهرة', 'شقة بنات فيها واي فاي', 'ازاي احجز زيارة؟', 'هل دفع العربون آمن؟'],
    help: {
      booking: 'افتح العقار واضغط حجز / زيارة، ثم اختر موعد الزيارة أو تاريخ الانتقال وأرسل الطلب. تحتاج إلى بريد موثّق. تابع الطلب من حسابي ثم حجوزاتي وزياراتي.',
      cancel: 'من حسابي ثم حجوزاتي وزياراتي: لكل طلب قادم زر لإعادة الجدولة وزر للإلغاء. الطلب المعاد جدولته ينتظر موافقة المالك من جديد.',
      verify: 'لتوثيق بريدك أدخل الرمز المكوّن من 6 أرقام المرسل بعد التسجيل، أو افتح رابط التوثيق ثم اضغط "لقد وثّقت". البريد الجامعي المدرج يمنحك شارة الطالب الموثّق. ولتوثيق هويتك أرسل مستنداتك من حسابي ثم التوثيق.',
      message: 'افتح العقار واضغط مراسلة. تظهر الردود في تبويب الرسائل.',
      save: 'اضغط القلب لحفظ العقار. تجده في تبويب المحفوظات حيث يمكنك مقارنة ثلاثة عقارات.',
      report: 'اضغط علامة البلاغ على العقار للإبلاغ عنه. وللإبلاغ عن رسالة اضغط مطولاً على رسالة وصلتك.',
      block: 'افتح المحادثة واضغط رمز الحظر. لن يستطيع هذا الشخص مراسلتك.',
      payment: 'يونيستاي لا يستقبل مدفوعات. لا ترسل عربوناً قبل معاينة المكان وتوقيع اتفاق، واطلب إيصالاً.',
      safety: 'عاين المكان قبل الدفع، وتأكد من حق الشخص في التأجير، ولا ترسل مالاً لحجز غرفة، وأبلغ عن أي شيء مريب من علامة البلاغ.',
      account: 'استخدم "نسيت كلمة المرور؟" في شاشة الدخول. ولحذف حسابك افتح حسابي واختر حذف الحساب.',
      recommend: 'تتعلّم التوصيات على جهازك من ميزانيتك وجامعتك وما حفظته وشاهدته وطلباتك وعمليات بحثك.',
      settings: 'غيّر اللغة والوضع الداكن من حسابي، وهناك أيضاً إشعارات الهاتف.',
    },
  },
};

const UNIVERSITY_AR = {
  'Cairo University, Giza': 'جامعة القاهرة',
  '6th of October University': 'جامعة 6 أكتوبر',
  'MSA University, October': 'جامعة MSA',
  'Ain Shams University': 'جامعة عين شمس',
};

/**
 * The criteria read from the message, as a phrase that starts with a space (or empty). `campus` is
 * what distances are measured from (measureCampus).
 */
function describe(filters, lang, campus) {
  const t = TEXT[lang];
  const parts = [];
  const named = (name) => (lang === 'ar' ? UNIVERSITY_AR[name] : name.split(',')[0]);
  if (filters.type) parts.push(t.type[filters.type]);
  if (filters.gender) parts.push(t.gender[filters.gender]);
  if (filters.minRent) parts.push(t.over(filters.minRent));
  if (filters.maxRent) parts.push(t.under(filters.maxRent));
  const university = filters.university && named(filters.university);
  const home = !filters.university && campus ? named(campus) : null;
  if (filters.walkMinutes) parts.push(t.walk(filters.walkMinutes, university || home));
  else if (university) parts.push(t.near(university));
  else if (home) parts.push(t.nearestTo(home));
  if (comparesOwn(filters, campus)) parts.push(t.ownDistances);
  if (filters.area) parts.push(t.in(filters.area));
  if (filters.amenities?.length) parts.push(filters.amenities.join(lang === 'ar' ? '، ' : ', '));
  return parts.length === 0 ? '' : ` (${parts.join(' · ')})`;
}

/**
 * The reply to one message: `{ intent, text, listings, suggestions }`. `listings` is the whole
 * public listing set; it is only read for a search. `homeCampus` is the student's university, or
 * null.
 */
function reply(message, language, listings = [], homeCampus = null) {
  const lang = LANGS.includes(language) ? language : 'en';
  const t = TEXT[lang];
  // A message written in Arabic is answered in Arabic whatever the app language is.
  const answerLang = /[؀-ۿ]/.test(message) ? 'ar' : lang;
  const a = TEXT[answerLang];
  // Listings hidden from students (lib/visibility.js) are neither shown nor read for area names.
  const shown = listings.filter((l) => l.hidden !== true);
  const areas = [...new Set(shown.map((l) => l.area).filter(Boolean))];
  const { intent, topic, filters } = understand(message, areas);
  const campus = measureCampus(filters, homeCampus);
  const nameOwn = comparesOwn(filters, campus);
  const answer = (text, found = [], suggestions = []) => ({
    intent, text, listings: found.map((l) => card(l, campus, nameOwn)), suggestions,
  });

  if (intent === 'help') return answer(a.help[topic], [], t.suggestions.slice(0, 2));
  if (intent === 'greeting') return answer(a.greeting, [], a.suggestions);
  if (intent === 'thanks') return answer(a.thanks);
  if (intent === 'unknown') return answer(a.unknown, [], a.suggestions);

  const found = search(shown, filters, campus);
  if (found.length > 0) {
    return answer(a.found(found.length, describe(filters, answerLang, campus)), found.slice(0, MAX_RESULTS));
  }
  if (filters.amenities.length > 0) {
    const looser = { ...filters, amenities: [] };
    const near = search(shown, looser, campus);
    if (near.length > 0) return answer(a.relaxed(describe(looser, answerLang, campus)), near.slice(0, MAX_RESULTS));
  }
  return answer(a.nothing(describe(filters, answerLang, campus)), [], a.suggestions.slice(0, 2));
}

// ---------------------------------------------------------------- limits

const WINDOW_MS = 10 * 60 * 1000;
const PER_WINDOW = 30;
// And in a day, counted from the day's first message.
const DAY_MS = 24 * 60 * 60 * 1000;
const PER_DAY = 100;

const sameDay = (usage, nowMs) => typeof usage?.dayStart === 'number' && nowMs - usage.dayStart < DAY_MS;

/** Whether the caller has used up the day's messages. */
function dayUsedUp(usage, nowMs) {
  return sameDay(usage, nowMs) && usage.dayCount >= PER_DAY;
}

/** The usage record after one more message, or null when the caller has used up the window or the day. */
function countMessage(usage, nowMs) {
  if (dayUsedUp(usage, nowMs)) return null;
  const day = sameDay(usage, nowMs)
    ? { dayStart: usage.dayStart, dayCount: usage.dayCount + 1 }
    : { dayStart: nowMs, dayCount: 1 };
  const fresh = !usage || typeof usage.windowStart !== 'number' || nowMs - usage.windowStart >= WINDOW_MS;
  if (fresh) return { windowStart: nowMs, count: 1, ...day };
  if (usage.count >= PER_WINDOW) return null;
  return { windowStart: usage.windowStart, count: usage.count + 1, ...day };
}

module.exports = {
  MAX_MESSAGE, PER_WINDOW, WINDOW_MS, PER_DAY, DAY_MS, dayUsedUp, normalize, priceRange, understand, search, reply,
  countMessage,
  // The word tables the apps copy, for the test that compares them.
  vocabulary: {
    universities: UNIVERSITIES, types: TYPES, genders: GENDERS, amenities: AMENITIES,
    areas: Object.entries(AREA_ALIASES), sorts: SORTS,
  },
};
