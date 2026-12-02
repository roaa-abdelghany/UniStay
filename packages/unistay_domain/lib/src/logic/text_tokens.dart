/// Words of listings and searches. One normaliser, used to build listing keywords and to read what
/// is typed, so that the two agree. [foldText], [stripArticle], [tokenize] and [wordsOf] are
/// mirrored by `functions/lib/text.js`: change both together
/// (`test/fixtures/search_cases.json` is checked on both sides).
library;

final RegExp _tokenPattern = RegExp(r'[\p{L}\p{N}]+', unicode: true);

/// Arabic short vowels and the other combining marks, the dagger alef and the tatweel.
final RegExp _marks = RegExp(r'[\u064B-\u065F\u0670\u0640]');
final RegExp _arabicDigit = RegExp(r'[\u0660-\u0669\u06F0-\u06F9]');
final RegExp _alefForms = RegExp(r'[\u0623\u0625\u0622\u0671]');

/// The Arabic article, "al".
const String arabicArticle = '\u0627\u0644';

/// Runs of letters or digits, lowercased. Works for Arabic script as well (letters are matched by
/// Unicode category).
List<String> tokenize(String text) =>
    _tokenPattern.allMatches(text.toLowerCase()).map((m) => m.group(0)!).toList();

/// [text] with Arabic and Persian digits written as 0 to 9.
String westernDigits(String text) => text.replaceAllMapped(_arabicDigit, (m) {
      final code = m[0]!.codeUnitAt(0);
      return '${code - (code >= 0x06F0 ? 0x06F0 : 0x0660)}';
    });

/// One spelling for text people type in different ways: lower case, western digits, no Arabic
/// marks, and one letter each for the forms of alef, for ya and alef maqsura, and for ta marbuta
/// and ha.
String foldText(String text) => westernDigits(text.toLowerCase())
    .replaceAll(_marks, '')
    .replaceAll(_alefForms, '\u0627')
    .replaceAll('\u0649', '\u064A')
    .replaceAll('\u0629', '\u0647');

/// A folded word without its leading Arabic article, when at least two letters are left.
String stripArticle(String word) =>
    word.startsWith(arabicArticle) && word.length >= 4 ? word.substring(2) : word;

/// A word as typed (without Arabic marks), folded, and folded without the article.
typedef SearchWord = ({String raw, String folded, String stem});

List<SearchWord> wordsOf(String text) => [
      for (final raw in tokenize(text.replaceAll(_marks, ''))) _word(raw),
    ];

SearchWord _word(String raw) {
  final folded = foldText(raw);
  return (raw: raw, folded: folded, stem: stripArticle(folded));
}

/// Words that say nothing about which listing is wanted, in their folded spelling.
const Set<String> searchFillerWords = {
  'a', 'an', 'the', 'in', 'at', 'on', 'of', 'for', 'to', 'and', 'or', 'with', 'near', 'nearby',
  'close', 'from', 'by', 'around', 'my', 'me', 'i', 'is', 'are', 'that', 'which', 'has', 'have',
  'some', 'any', 'please', 'want', 'wants', 'need', 'needs', 'looking', 'look', 'find', 'search',
  'show', 'place', 'places', 'room', 'rooms', 'stay', 'housing', 'accommodation', 'listing',
  'listings',
  'في', 'فيه', 'فيها', 'من', 'علي', 'عند', 'قرب', 'قريب', 'قريبه', 'جنب', 'مع', 'و', 'او', 'الي',
  'انا', 'عايز', 'عايزه', 'عاوز', 'عاوزه', 'محتاج', 'محتاجه', 'ابحث', 'دور', 'بدور', 'سكن',
  'مكان', 'غرفه', 'غرف', 'اوضه', 'اوض',
};

bool isFillerWord(SearchWord word) =>
    searchFillerWords.contains(word.folded) || searchFillerWords.contains(word.stem);

/// The words a listing has to contain to match [search]: every word but the fillers, so "flat near
/// MSA with wifi" does not ask for "near". A search made only of fillers keeps them all.
List<SearchWord> searchTerms(String search) {
  final words = wordsOf(search);
  final wanted = words.where((w) => !isFillerWord(w)).toList();
  return wanted.isEmpty ? words : wanted;
}
