/// Reads a typed search as the assistant reads a message: the port of the sentence parser of
/// `functions/lib/assistant.js`. Change both together; `test/fixtures/search_cases.json` is
/// checked on both sides.
library;

import '../enums.dart';
import '../models/filter_state.dart';
import 'text_tokens.dart';

/// The word tables of `functions/lib/assistant.js`, in its order: the first entry of a table whose
/// words appear wins.
abstract final class SearchVocabulary {
  static const Map<String, List<String>> universities = {
    'MSA University, October': ['msa', 'العلوم الحديثه', 'ام اس ايه'],
    'Ain Shams University': ['ain shams', 'asu', 'عين شمس'],
    'Cairo University, Giza': ['cairo university', 'cairo uni', 'cu', 'جامعه القاهره'],
    '6th of October University': ['6th of october', 'o6u', 'october university', 'جامعه 6 اكتوبر', 'جامعه اكتوبر', 'السادس من اكتوبر'],
  };

  static const Map<String, List<String>> types = {
    'Private Room': ['private room', 'single room', 'غرفه خاصه', 'غرفه سنجل', 'اوضه خاصه', 'غرفه لوحدي'],
    'Shared Room': ['shared', 'sharing', 'مشترك', 'مشتركه'],
    'Apartment': ['apartment', 'flat', 'studio', 'شقه', 'شقق', 'استوديو'],
    'Bed': ['bed', 'سرير'],
  };

  static const Map<String, List<String>> genders = {
    'Female': ['female', 'girl', 'women', 'woman', 'ladies', 'بنات', 'طالبات', 'سيدات'],
    'Male': ['male', 'boy', 'men', 'man', 'guys', 'ولاد', 'اولاد', 'شباب', 'ذكور'],
  };

  static const Map<String, List<String>> amenities = {
    'Wi-Fi': ['wifi', 'wi-fi', 'internet', 'واي فاي', 'انترنت', 'نت'],
    'Air Conditioning': ['ac', 'a/c', 'air conditioning', 'air conditioner', 'تكييف', 'مكيف'],
    'Washing Machine': ['washer', 'washing machine', 'laundry', 'غساله'],
    'Private Bathroom': ['private bathroom', 'private bath', 'حمام خاص'],
    'Constant Electricity': ['constant electricity', '24/7 power', 'كهرباء مستمره'],
    'Security': ['security', 'guard', 'امن', 'حراسه'],
    'Parking': ['parking', 'garage', 'جراج', 'موقف عربيات'],
    'Furnished': ['furnished', 'مفروش', 'مفروشه'],
  };

  /// Arabic names of areas, by the folded English name.
  static const Map<String, List<String>> areas = {
    'dokki': ['الدقي', 'دقي'],
    'nasr city': ['مدينه نصر'],
    'heliopolis': ['مصر الجديده', 'هليوبوليس'],
    'maadi': ['المعادي', 'معادي'],
    'sheikh zayed': ['الشيخ زايد', 'زايد'],
    'abbasiya': ['العباسيه', 'عباسيه'],
    'mohandessin': ['المهندسين'],
    'new cairo': ['القاهره الجديده', 'التجمع'],
    'al-hosary': ['الحصري', 'hosary'],
    '2nd district': ['الحي الثاني'],
    'giza square': ['ميدان الجيزه'],
  };

  static const Map<String, List<String>> sorts = {
    'price': ['cheap', 'cheapest', 'affordable', 'lowest price', 'رخيص', 'رخيصه', 'ارخص', 'اقتصادي'],
    'distance': ['near', 'nearest', 'close', 'closest', 'walking', 'قريب', 'قريبه', 'اقرب', 'جنب'],
    'rating': ['best', 'top rated', 'highest rated', 'احسن', 'افضل', 'اعلي تقييم'],
  };
}

/// What a sentence names. Fields it does not name are null or empty.
class ParsedSearch {
  const ParsedSearch({
    this.university,
    this.type,
    this.gender,
    this.amenities = const [],
    this.area,
    this.sort,
    this.minRent,
    this.maxRent,
    this.walkMinutes,
    this.rest = '',
    this.excludes = false,
  });

  /// A university as the catalog names it.
  final String? university;
  final PropertyType? type;
  final GenderPref? gender;

  /// Amenity ids, `Furnished` among them.
  final List<String> amenities;

  /// One of the `areas` given to [parseSearch], as given.
  final String? area;

  /// `price`, `distance` or `rating`.
  final String? sort;
  final int? minRent;
  final int? maxRent;

  /// The walking time asked for ("10 minutes walk from MSA"), 1 to 120 minutes. With a
  /// [university], the walk is from its campus.
  final int? walkMinutes;

  /// The words left to search for: those not read as one of the fields above (the area's words
  /// stay), without the words that only filled the sentence.
  final String rest;

  /// The sentence ruled something out ("without parking"). There is no filter for that, so the
  /// thing is left unselected and its words are not searched for.
  final bool excludes;
}

typedef _Span = ({int start, int end});

final RegExp _thousands = RegExp(r'(\d)[,\u066C](?=\d{3}\b)');
final RegExp _spaces = RegExp(r'\s+');
final RegExp _ascii = RegExp(r'^[\x20-\x7e]+$');
final RegExp _wordCharacter = RegExp(r'[\p{L}\p{N}]', unicode: true);

String _normalise(String text) => foldText(text)
    .replaceAllMapped(_thousands, (m) => m[1]!)
    .replaceAll(_spaces, ' ')
    .trim();

/// Where the [terms] appear in the normalised [text]. Latin terms match whole words (with an
/// optional plural s). Arabic terms may carry attached prefixes, so they match inside a word
/// unless the term is short; the span then covers the whole word.
List<_Span> _find(String text, Iterable<String> terms) {
  final found = <_Span>[];
  for (final term in terms) {
    final t = _normalise(term);
    final escaped = RegExp.escape(t);
    if (_ascii.hasMatch(t)) {
      for (final m in RegExp('(^|[^a-z0-9])${escaped}s?(?=\$|[^a-z0-9])').allMatches(text)) {
        found.add((start: m.start + m[1]!.length, end: m.end));
      }
    } else if (t.length > 3) {
      for (var at = text.indexOf(t); at >= 0; at = text.indexOf(t, at + t.length)) {
        var start = at;
        var end = at + t.length;
        while (start > 0 && _wordCharacter.hasMatch(text[start - 1])) {
          start--;
        }
        while (end < text.length && _wordCharacter.hasMatch(text[end])) {
          end++;
        }
        found.add((start: start, end: end));
      }
    } else {
      final short = RegExp('(^|\\s)(?:و|ال|ب|وال)?$escaped(?=\$|\\s|[؟?!.،,])');
      for (final m in short.allMatches(text)) {
        found.add((start: m.start + m[1]!.length, end: m.end));
      }
    }
  }
  return found;
}

/// Before a thing, these say it is not wanted; one small word may stand between ("without a",
/// "not in", "non-").
final RegExp _negator = RegExp(
    r'(^|[^\p{L}\p{N}])(?:و)?(?:without|not|non|no|بدون|من غير|غير|مش|بلا)(?:\s+(?:a|an|any|the|in|at|near|في))?[\s-]+$',
    unicode: true);

/// Between a thing ruled out and the next one, these rule that one out as well.
final RegExp _alsoNot = RegExp(r'^\s*(?:or|nor|او|ولا)(?:\s+(?:a|an|any|the|in|at|near|في))?\s+$');

/// The parts of the normalised [text] that rule one of [terms] out, each from its negating word to
/// the end of the thing.
List<_Span> _ruledOut(String text, Iterable<String> terms) {
  final found = _find(text, terms)..sort((a, b) => a.start - b.start);
  final out = <_Span>[];
  for (final span in found) {
    final negator = _negator.firstMatch(text.substring(0, span.start));
    if (negator != null) {
      out.add((start: negator.start + negator[1]!.length, end: span.end));
    } else if (out.isNotEmpty &&
        span.start >= out.last.end &&
        _alsoNot.hasMatch(text.substring(out.last.end, span.start))) {
      out.add((start: out.last.end, end: span.end));
    }
  }
  return out;
}

/// Where the [terms] are asked for: where they appear outside what is [excluded].
List<_Span> _wanted(String text, Iterable<String> terms, List<_Span> excluded) => [
      for (final s in _find(text, terms))
        if (!excluded.any((x) => s.start < x.end && s.end > x.start)) s,
    ];

/// The first entry of [table] whose words are asked for. The words of every entry that appears are
/// added to [used]: the others name the same field, so they are not searched for either.
String? _first(String text, Map<String, List<String>> table, List<_Span> excluded, List<_Span> used) {
  String? first;
  for (final MapEntry(key: value, value: terms) in table.entries) {
    final spans = _wanted(text, terms, excluded);
    if (spans.isEmpty) continue;
    first ??= value;
    used.addAll(spans);
  }
  return first;
}

const String _number = r'(\d+(?:\.\d+)?)\s*(k\b|الاف|الف)?';
const String _currency = r'(?:egp|le|l\.e\.?|pounds?|جنيه|ج\.م)';
final RegExp _between =
    RegExp('(?:between|from|بين|من)\\s*$_number\\s*(?:and|to|-|و|الي|ل)\\s*$_number');
/// "Not more than" is a ceiling and "not less than" a floor, so neither pattern reads the words
/// after a "no" or "not" as its own.
const String _notNegated = r'(?<!\bno )(?<!\bnot )(?<!مش )';
final RegExp _over = RegExp(
    '$_notNegated(?:over|above|more than|at least|no less than|not less than|not under|not below|اكتر من|اكثر من|فوق|مش اقل من)\\s*(?:$_currency)?\\s*$_number');
final RegExp _under = RegExp(
    '$_notNegated(?:under|below|less than|max(?:imum)?|up to|cheaper than|within|budget(?: is| of)?|no more than|not more than|not over|not above|اقل من|تحت|حد اقصي|ميزانيتي|ميزانيه|بحدود|في حدود|لحد|مش اكتر من|مش اكثر من)\\s*(?:$_currency)?\\s*$_number');
final RegExp _withCurrency = RegExp('$_number\\s*$_currency');
final RegExp _thousandsK = RegExp(r'(\d+(?:\.\d+)?)\s*(k)\b');
final RegExp _bareAmount = RegExp(r'(?:^|\s)(\d{4,5})(?:$|\s|[?!.])');
final RegExp _trailingCurrency = RegExp('\\s*$_currency(?![a-z])');

/// Words that may come before a walking time and belong to it.
const String _walkLead =
    r'(?:(?<![a-z])(?:within|under|less than|up to|max(?:imum)?(?: of)?|about|around|only|no more than|not more than|not over|a)\s+)*';
const String _walkLeadArabic =
    r'(?:(?:و)?(?:علي بعد|علي مسافه|مسافه|في حدود|بحدود|حوالي|اقل من|مش اكتر من|مش اكثر من|لحد|خلال)\s+)*';
const String _minutes = r'(\d{1,3})(?:\s*-\s*|\s*)(?:minutes?|mins?)';
const String _minutesArabic = r'(\d{1,3})\s*(?:دقيقه|دقايق|دقائق)';
const String _onFootArabic =
    r'(?:(?:مشيا|مشي|سيرا|سير|ماشي)(?:\s+علي\s+(?:الاقدام|رجليك|رجلي|الرجل))?|علي\s+(?:الاقدام|رجليك|رجلي|الرجل)|بالرجل)';

/// "10 minutes walk", "a 10-min walk", "walking distance of 10 minutes", "١٠ دقايق مشي" and
/// "مشي ١٠ دقايق". One group of the four holds the number.
final RegExp _walkingTime = RegExp(
    [
      '$_walkLead(?<!\\d)$_minutes(?:\'s|’s|\'|’)?(?:\\s*-\\s*|\\s+)(?:away\\s+)?(?:walk(?:ing)?(?:\\s+distance)?|on foot)(?![a-z])(?:\\s+away(?![a-z]))?',
      '$_walkLead(?<![a-z])walk(?:ing)?(?:\\s+distance)?(?:\\s+(?:of|is))?\\s*:?\\s+$_walkLead$_minutes(?![a-z])',
      '$_walkLeadArabic(?<!\\d)$_minutesArabic\\s+$_onFootArabic(?![\\p{L}\\p{N}])',
      '$_walkLeadArabic(?<![\\p{L}\\p{N}])(?:و)?$_onFootArabic\\s+(?:(?:لمده|حوالي)\\s+)?$_minutesArabic(?![\\p{L}\\p{N}])',
    ].join('|'),
    unicode: true);

/// The walking time asked for in the normalised [text] and where it is written, or null.
({int minutes, _Span span})? _walk(String text) {
  for (final m in _walkingTime.allMatches(text)) {
    final minutes = int.parse(m[1] ?? m[2] ?? m[3] ?? m[4]!);
    if (minutes >= 1 && minutes <= FilterState.walkMinutesMax) {
      return (minutes: minutes, span: (start: m.start, end: m.end));
    }
  }
  return null;
}

/// A rent between 500 and 100,000, or null.
int? _amount(String digits, String? thousand) {
  final n = (double.parse(digits) * (thousand == null ? 1 : 1000)).round();
  return n >= 500 && n <= 100000 ? n : null;
}

/// The rent range read from phrases such as "under 3000", "4k" or "بين ٢٠٠٠ و ٣٠٠٠" in the
/// normalised [text]; the words read are added to [used].
({int? min, int? max}) _priceRange(String text, List<_Span> used) {
  void use(Match m) {
    final currency = _trailingCurrency.matchAsPrefix(text, m.end);
    used.add((start: m.start, end: currency?.end ?? m.end));
  }

  final between = _between.firstMatch(text);
  if (between != null) {
    final a = _amount(between[1]!, between[2] ?? between[4]);
    final b = _amount(between[3]!, between[4]);
    if (a != null && b != null) {
      use(between);
      return a < b ? (min: a, max: b) : (min: b, max: a);
    }
  }
  int? read(RegExpMatch? m) {
    if (m == null) return null;
    final value = _amount(m[1]!, m[2]);
    if (value != null) use(m);
    return value;
  }

  final min = read(_over.firstMatch(text));
  var max = read(_under.firstMatch(text));
  if (min == null && max == null) {
    final bare = _withCurrency.firstMatch(text) ?? _thousandsK.firstMatch(text);
    if (bare != null) {
      max = read(bare);
    } else {
      final alone = _bareAmount.firstMatch(text);
      if (alone != null) {
        max = _amount(alone[1]!, null);
        if (max != null) use(alone);
      }
    }
  }
  return (min: min, max: max);
}

/// The words that name [area], an Arabic name counting for its English one.
List<String> _areaTerms(String area) {
  final key = _normalise(area);
  return key.length < 3 ? const [] : [key, ...?SearchVocabulary.areas[key]];
}

/// The area of [areas] asked for in [text], as given.
String? _findArea(String text, Iterable<String> areas, List<_Span> excluded) {
  for (final area in areas) {
    if (_wanted(text, _areaTerms(area), excluded).isNotEmpty) return area;
  }
  return null;
}

/// Words that only fill a sentence that named something: they are not searched for.
const Set<String> _sentenceWords = {
  'egp', 'le', 'pound', 'pounds', 'month', 'monthly', 'per', 'rent', 'price', 'budget', 'student',
  'students', 'distance', 'walk',
  'جنيه', 'شهر', 'شهريا', 'ايجار', 'سعر', 'ميزانيه', 'طالب', 'طلاب', 'طلبه',
};

/// Left over from a university's name once the university is a filter.
const Set<String> _universityWords = {'university', 'uni', 'college', 'جامعه'};

/// The words of [text] outside the [used] spans of its normalised form, as typed where nothing of
/// a word was used.
String _rest(String text, List<_Span> used, {required bool university}) {
  bool wanted(String word) => wordsOf(word).any((w) =>
      !isFillerWord(w) &&
      !_sentenceWords.contains(w.stem) &&
      !(university && _universityWords.contains(w.stem)));

  final kept = <String>[];
  // The position of each word in the normalised text, which is its words joined by one space.
  var at = 0;
  for (final typed in text.split(_spaces)) {
    final word = _normalise(typed);
    if (word.isEmpty) continue;
    final start = at;
    final end = start + word.length;
    at = end + 1;
    final overlapping = [
      for (final s in used)
        if (s.start < end && s.end > start) s,
    ];
    if (overlapping.isEmpty) {
      if (wanted(typed)) kept.add(typed);
      continue;
    }
    final left = StringBuffer();
    for (var i = start; i < end; i++) {
      final taken = overlapping.any((s) => i >= s.start && i < s.end);
      left.write(taken ? ' ' : word[i - start]);
    }
    kept.addAll(tokenize(left.toString()).where(wanted));
  }
  return kept.join(' ');
}

/// Reads [text] for a university, type, gender, facilities, rent range, walking time, sort wish
/// and, when [areas] are given, an area. What the sentence rules out ("no parking", "بدون تكييف") is not
/// selected.
ParsedSearch parseSearch(String text, {Iterable<String> areas = const []}) {
  final normalised = _normalise(text);
  final excluded = _ruledOut(normalised, [
    for (final table in [
      SearchVocabulary.universities,
      SearchVocabulary.types,
      SearchVocabulary.genders,
      SearchVocabulary.amenities,
      SearchVocabulary.sorts,
    ])
      for (final terms in table.values) ...terms,
    for (final area in areas) ..._areaTerms(area),
  ]);
  final used = <_Span>[...excluded];
  final university = _first(normalised, SearchVocabulary.universities, excluded, used);
  final type = _first(normalised, SearchVocabulary.types, excluded, used);
  final gender = _first(normalised, SearchVocabulary.genders, excluded, used);
  final amenities = <String>[];
  for (final MapEntry(key: id, value: terms) in SearchVocabulary.amenities.entries) {
    final spans = _wanted(normalised, terms, excluded);
    if (spans.isEmpty) continue;
    amenities.add(id);
    used.addAll(spans);
  }
  final sort = _first(normalised, SearchVocabulary.sorts, excluded, used);
  final walk = _walk(normalised);
  var priced = normalised;
  if (walk != null) {
    used.add(walk.span);
    // The minutes are not a price, and the words before them ("under 10 minutes") bound no rent.
    priced = normalised.replaceRange(walk.span.start, walk.span.end, '|' * (walk.span.end - walk.span.start));
  }
  final price = _priceRange(priced, used);
  return ParsedSearch(
    university: university,
    type: type == null ? null : PropertyType.fromLabel(type),
    gender: gender == null ? null : GenderPref.fromLabel(gender),
    amenities: amenities,
    area: _findArea(normalised, areas, excluded),
    sort: sort,
    minRent: price.min,
    maxRent: price.max,
    walkMinutes: walk?.minutes,
    rest: _rest(text, used, university: university != null),
    excludes: excluded.isNotEmpty,
  );
}
