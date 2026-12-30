///|
/// 英語の文にはほぼ必ず含まれ、日本語の文に混ぜる英単語 (`printer`) や名前 (`GitHub Actions`) には含まれにくい語。代名詞・助動詞・冠詞・前置詞・接続詞など
let function_words : Set[String] = Set([
  "a", "an", "the", "this", "that", "these", "those", "i", "me", "my", "mine", "you",
  "your", "yours", "he", "him", "his", "she", "her", "it", "its", "we", "us", "our",
  "they", "them", "their", "am", "is", "are", "was", "were", "be", "been", "being",
  "do", "does", "did", "have", "has", "had", "will", "would", "can", "could", "shall",
  "should", "may", "might", "must", "not", "and", "or", "but", "if", "so", "as",
  "because", "while", "when", "where", "what", "which", "who", "why", "how", "than",
  "im", "ive", "dont", "cant", "didnt", "doesnt", "isnt", "wasnt", "wont", "thats",
  "youre", "theyre", "gonna", "wanna", "gotta", "then", "to", "of", "in", "on", "at",
  "by", "for", "from", "with", "without", "into", "about", "there", "here",
])

///|
/// カーソルの左の文章 `left` が、英語の文の途中で終わっているか。
/// 同じ行の最後の日本語より後ろに、`function_words` を含む 2 語以上があれば、英語の文とみなす。
pub fn is_in_sentence(left : String) -> Bool {
  let words : Array[String] = []
  let word = StringBuilder()
  let mut is_empty = true
  let finish = () => {
    if !is_empty {
      words.push(word.to_string())
      word.reset()
      is_empty = true
    }
  }
  // 長い文章のすべてを調べないように、カーソルの近くに限る
  let chars = left.to_array()
  for c in chars[@cmp.maximum(chars.length() - LEFT_LENGTH, 0):] {
    if c.is_ascii_alphabetic() || (c == '\'' && !is_empty) {
      word.write_char(c)
      is_empty = false
    } else {
      finish()
      if c == '\n' || is_japanese_text(c) {
        words.clear()
      }
    }
  }
  finish()
  words.length() >= 2 && words.any(is_function_word)
}

///|
/// `left` に続く打鍵 `typed` が、英語の文かもしれないか。空白を含むか、英語の文に続く打鍵
pub fn may_be_sentence(left : String, typed : String) -> Bool {
  typed.contains(" ") || is_in_sentence(left)
}

///|
/// かな・漢字。約物は含まない。
pub fn is_japanese(c : Char) -> Bool {
  c is ('ぁ'..<='ゖ' | 'ァ'..<='ヺ' | 'ー') || is_kanji(c)
}

///|
pub fn is_kanji(c : Char) -> Bool {
  c is ('々' | '\u{3400}'..<='\u{4DBF}' | '\u{4E00}'..<='\u{9FFF}')
}

///|
const LEFT_LENGTH : Int32 = 100

///|
/// かな・漢字と、日本語の約物
fn is_japanese_text(c : Char) -> Bool {
  c
  is ('\u{3000}'..<='\u{30FF}'
  | '\u{3400}'..<='\u{9FFF}'
  | '\u{FF00}'..<='\u{FFEF}')
}

///|
/// すべて大文字の語は、略語 (`IT`・`US`) とみなす。
fn is_function_word(word : String) -> Bool {
  if word.length() > 1 && word.iter().all(c => !c.is_ascii_lowercase()) {
    return false
  }
  let word = word.to_lower()
  // `don't`・`I'm`
  let stem = word.split("'").next().unwrap().to_owned()
  word.has_suffix("n't") || function_words.contains(stem)
}
