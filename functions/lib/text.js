'use strict';

// The text normaliser for listing keywords and search, mirrored from
// packages/unistay_domain/lib/src/logic/text_tokens.dart. Change both together: the cases in
// packages/unistay_domain/test/fixtures/search_cases.json run on both sides.

// Arabic short vowels and the other combining marks, the dagger alef and the tatweel.
const MARKS = /[\u064B-\u065F\u0670\u0640]/g;
const MAX_KEYWORDS = 200;
const MAX_PREFIX = 10;

/**
 * One spelling for text people type in different ways: lower case, western digits, no Arabic
 * marks, and one letter each for the forms of alef, for ya and alef maqsura, and for ta marbuta
 * and ha.
 */
function foldText(text) {
  return String(text || '')
    .toLowerCase()
    .replace(/[\u0660-\u0669]/g, (d) => String(d.charCodeAt(0) - 0x0660))
    .replace(/[\u06F0-\u06F9]/g, (d) => String(d.charCodeAt(0) - 0x06f0))
    .replace(MARKS, '')
    .replace(/[\u0623\u0625\u0622\u0671]/g, '\u0627')
    .replace(/\u0649/g, '\u064A')
    .replace(/\u0629/g, '\u0647');
}

/** A folded word without its leading Arabic article, when at least two letters are left. */
function stripArticle(word) {
  return word.startsWith('\u0627\u0644') && word.length >= 4 ? word.slice(2) : word;
}

/** Runs of letters or digits, lower cased. */
function tokenize(text) {
  return String(text || '').toLowerCase().match(/[\p{L}\p{N}]+/gu) || [];
}

/** Each word as typed (without Arabic marks), folded, and folded without the article. */
function wordsOf(text) {
  return tokenize(String(text || '').replace(MARKS, '')).map((raw) => {
    const folded = foldText(raw);
    return { raw, folded, stem: stripArticle(folded) };
  });
}

/**
 * The search keywords of a listing, from its title, area, address, university and type: each word
 * folded and without the article, and also as typed where that differs (apps that search without
 * folding ask for that). Whole words come first, then their prefixes of 2 to 10 characters, so
 * the cut at 200 entries drops prefixes before words. Same as `Property.keywordsFor`.
 */
function keywordsFor(texts) {
  const words = texts.flatMap(wordsOf);
  const whole = [
    ...words.map((w) => w.stem),
    ...words.filter((w) => w.raw !== w.stem).map((w) => w.raw),
  ];
  const out = new Set(whole);
  for (const word of whole) {
    const chars = [...word];
    for (let k = 2; k <= chars.length && k <= MAX_PREFIX; k++) out.add(chars.slice(0, k).join(''));
  }
  return [...out].slice(0, MAX_KEYWORDS);
}

module.exports = { MAX_KEYWORDS, foldText, stripArticle, tokenize, wordsOf, keywordsFor };
