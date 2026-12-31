///|
let table : Map[String, String] = {
  "a": "あ",
  "i": "い",
  "u": "う",
  "e": "え",
  "o": "お",
  "ka": "か",
  "ki": "き",
  "ku": "く",
  "ke": "け",
  "ko": "こ",
  "kya": "きゃ",
  "kyi": "きぃ",
  "kyu": "きゅ",
  "kye": "きぇ",
  "kyo": "きょ",
  "ga": "が",
  "gi": "ぎ",
  "gu": "ぐ",
  "ge": "げ",
  "go": "ご",
  "gya": "ぎゃ",
  "gyi": "ぎぃ",
  "gyu": "ぎゅ",
  "gye": "ぎぇ",
  "gyo": "ぎょ",
  "sa": "さ",
  "si": "し",
  "su": "す",
  "se": "せ",
  "so": "そ",
  "sha": "しゃ",
  "shi": "し",
  "shu": "しゅ",
  "she": "しぇ",
  "sho": "しょ",
  "sya": "しゃ",
  "syi": "しぃ",
  "syu": "しゅ",
  "sye": "しぇ",
  "syo": "しょ",
  "za": "ざ",
  "zi": "じ",
  "zu": "ず",
  "ze": "ぜ",
  "zo": "ぞ",
  "ja": "じゃ",
  "ji": "じ",
  "ju": "じゅ",
  "je": "じぇ",
  "jo": "じょ",
  "jya": "じゃ",
  "jyi": "じぃ",
  "jyu": "じゅ",
  "jye": "じぇ",
  "jyo": "じょ",
  "zya": "じゃ",
  "zyi": "じぃ",
  "zyu": "じゅ",
  "zye": "じぇ",
  "zyo": "じょ",
  "ta": "た",
  "ti": "ち",
  "tu": "つ",
  "te": "て",
  "to": "と",
  "chi": "ち",
  "tsu": "つ",
  "cha": "ちゃ",
  "chu": "ちゅ",
  "che": "ちぇ",
  "cho": "ちょ",
  "tya": "ちゃ",
  "tyi": "ちぃ",
  "tyu": "ちゅ",
  "tye": "ちぇ",
  "tyo": "ちょ",
  "tsa": "つぁ",
  "tsi": "つぃ",
  "tse": "つぇ",
  "tso": "つぉ",
  "thi": "てぃ",
  "twu": "とぅ",
  "da": "だ",
  "di": "ぢ",
  "du": "づ",
  "de": "で",
  "do": "ど",
  "dya": "ぢゃ",
  "dyi": "ぢぃ",
  "dyu": "ぢゅ",
  "dye": "ぢぇ",
  "dyo": "ぢょ",
  "dha": "でゃ",
  "dhi": "でぃ",
  "dhu": "でゅ",
  "dhe": "でぇ",
  "dho": "でょ",
  "dwu": "どぅ",
  "na": "な",
  "ni": "に",
  "nu": "ぬ",
  "ne": "ね",
  "no": "の",
  "nya": "にゃ",
  "nyi": "にぃ",
  "nyu": "にゅ",
  "nye": "にぇ",
  "nyo": "にょ",
  "nn": "ん",
  "n'": "ん",
  "xn": "ん",
  "ha": "は",
  "hi": "ひ",
  "hu": "ふ",
  "he": "へ",
  "ho": "ほ",
  "hya": "ひゃ",
  "hyi": "ひぃ",
  "hyu": "ひゅ",
  "hye": "ひぇ",
  "hyo": "ひょ",
  "fu": "ふ",
  "fa": "ふぁ",
  "fi": "ふぃ",
  "fe": "ふぇ",
  "fo": "ふぉ",
  "fya": "ふゃ",
  "fyu": "ふゅ",
  "fyo": "ふょ",
  "ba": "ば",
  "bi": "び",
  "bu": "ぶ",
  "be": "べ",
  "bo": "ぼ",
  "bya": "びゃ",
  "byi": "びぃ",
  "byu": "びゅ",
  "bye": "びぇ",
  "byo": "びょ",
  "pa": "ぱ",
  "pi": "ぴ",
  "pu": "ぷ",
  "pe": "ぺ",
  "po": "ぽ",
  "pya": "ぴゃ",
  "pyi": "ぴぃ",
  "pyu": "ぴゅ",
  "pye": "ぴぇ",
  "pyo": "ぴょ",
  "ma": "ま",
  "mi": "み",
  "mu": "む",
  "me": "め",
  "mo": "も",
  "mya": "みゃ",
  "myi": "みぃ",
  "myu": "みゅ",
  "mye": "みぇ",
  "myo": "みょ",
  "ya": "や",
  "yu": "ゆ",
  "yo": "よ",
  "ye": "いぇ",
  "ra": "ら",
  "ri": "り",
  "ru": "る",
  "re": "れ",
  "ro": "ろ",
  "rya": "りゃ",
  "ryi": "りぃ",
  "ryu": "りゅ",
  "rye": "りぇ",
  "ryo": "りょ",
  "wa": "わ",
  "wo": "を",
  "wi": "うぃ",
  "we": "うぇ",
  "wha": "うぁ",
  "who": "うぉ",
  "va": "ゔぁ",
  "vi": "ゔぃ",
  "vu": "ゔ",
  "ve": "ゔぇ",
  "vo": "ゔぉ",
  "xa": "ぁ",
  "xi": "ぃ",
  "xu": "ぅ",
  "xe": "ぇ",
  "xo": "ぉ",
  "la": "ぁ",
  "li": "ぃ",
  "lu": "ぅ",
  "le": "ぇ",
  "lo": "ぉ",
  "xya": "ゃ",
  "xyu": "ゅ",
  "xyo": "ょ",
  "lya": "ゃ",
  "lyu": "ゅ",
  "lyo": "ょ",
  "xtu": "っ",
  "xtsu": "っ",
  "ltu": "っ",
  "ltsu": "っ",
  "xwa": "ゎ",
  "lwa": "ゎ",
}

///|
/// 使う人が少ない綴り。英単語 (`code`・`ci`・`there`) の一部のことが多いので、`table` と区別する。
let rare_table : Map[String, String] = {
  "ca": "か",
  "ci": "し",
  "cu": "く",
  "ce": "せ",
  "co": "こ",
  "cya": "ちゃ",
  "cyi": "ちぃ",
  "cyu": "ちゅ",
  "cye": "ちぇ",
  "cyo": "ちょ",
  "tha": "てゃ",
  "thu": "てゅ",
  "the": "てぇ",
  "tho": "てょ",
}

///|
/// 促音になる子音。`nn` は「ん」。
fn doubles(c : Char) -> Bool {
  c is ('b'..<='d' | 'f'..<='h' | 'j'..<='m' | 'p'..<='t' | 'v'..<='z')
}

///|
pub fn is_vowel(c : Char) -> Bool {
  c is ('a' | 'i' | 'u' | 'e' | 'o')
}

///|
/// 1 回の解釈で進む記号の数と、できるかな
pub struct Kana {
  length : Int32
  kana : String
  /// 使う人が少ない綴り (`ca`) か
  is_rare : Bool
}

///|
/// `units` が、`at` から読む記号の数の最大
pub const LOOKAHEAD : Int32 = 4

///|
/// 記号列の `at` 文字目から始まるかなの解釈すべて。長いものから並ぶ。ローマ字として解釈できなければ空。
///
/// - `n` は、続きが母音・`y` にならないとき「ん」になる。`nn` の後が母音なら (`konnichiha`)、
///   「ん」が `nn` の場合と `n` の場合の両方を返し、どちらにするかは変換に任せる。
/// - `-` は、かなになる文字の直後なら長音になる。
pub fn units(symbols : ArrayView[Char], at : Int32) -> Array[Kana] {
  let c = symbols[at]
  let next = symbols.get(at + 1)
  let units = []
  for length = LOOKAHEAD; length > 0; length = length - 1 {
    if at + length > symbols.length() {
      continue
    }
    let spelling = String::from_array(symbols[at:at + length])
    if table.get(spelling) is Some(kana) {
      units.push({ length, kana, is_rare: false, })
    }
    if rare_table.get(spelling) is Some(kana) {
      units.push({ length, kana, is_rare: true, })
    }
  }
  let single = match (c, next) {
    ('n', None) => Some("ん")
    ('n', Some('n')) =>
      if symbols.get(at + 2) is Some(after) && is_vowel(after) {
        Some("ん")
      } else {
        None
      }
    ('n', Some(d)) if !is_vowel(d) && d != 'y' && d != '\'' => Some("ん")
    (_, Some(d)) if c == d && doubles(c) => Some("っ")
    ('-', _) if at > 0 &&
      (
        is_vowel(symbols[at - 1]) ||
        symbols[at - 1] == 'n' ||
        is_kana_char(symbols[at - 1])
      ) => Some("ー")
    _ if is_kana_char(c) || c is ('ー' | '、' | '。' | '・') =>
      Some(c.to_string())
    _ => None
  }
  if single is Some(kana) {
    units.push({ length: 1, kana, is_rare: false, })
  }
  units
}

///|
fn is_kana_char(c : Char) -> Bool {
  c is ('ぁ'..<='ゖ' | 'ァ'..<='ヺ')
}

///|
/// 記号列全体を、それぞれの位置で最も長い解釈で読む。ローマ字として解釈できない文字は、そのまま 1 つの単位にする。
pub fn read(symbols : ArrayView[Char]) -> Array[Kana] {
  let read = []
  let mut at = 0
  while at < symbols.length() {
    let kana = match units(symbols, at) {
      [kana, ..] => kana
      [] => { length: 1, kana: symbols[at].to_string(), is_rare: false, }
    }
    read.push(kana)
    at += kana.length
  }
  read
}

///|
/// 変換せずに、かなにする。ローマ字として解釈できない文字はそのまま残す。
pub fn to_kana(symbols : ArrayView[Char]) -> String {
  read(symbols).map(k => k.kana).join("")
}

///|
/// 続きの打鍵でかなになる、打ちかけの綴り (`k`・`sh`)
let pending_spellings : Set[String] = {
  let spellings = Set([])
  for spelling, _ in table {
    for end in 1..<spelling.length() {
      let head = spelling[:end].to_owned()
      if !table.contains(head) {
        spellings.insert(head)
      }
    }
  }
  spellings
}

///|
/// `at` から末尾までが、打ちかけの綴りか。末尾の `n` は「ん」になるので含まない。
pub fn is_pending(symbols : ArrayView[Char], at : Int32) -> Bool {
  symbols.length() - at < 4 &&
  symbols[at:] != ['n'] &&
  pending_spellings.contains(String::from_array(symbols[at:]))
}

///|
/// `at` から末尾までを、かなと打ちかけの綴りだけで読めるか。使う人が少ない綴りは、読めないとみなす。
pub fn is_readable(symbols : ArrayView[Char], at : Int32) -> Bool {
  at == symbols.length() ||
  is_pending(symbols, at) ||
  units(symbols, at).any(unit => {
    !unit.is_rare && is_readable(symbols, at + unit.length)
  })
}

///|
/// すべてかなとして読めるか。`is_readable` と違い、打ちかけの綴りは読めないとみなす。
pub fn is_kana(symbols : ArrayView[Char]) -> Bool {
  read(symbols)
  .iter()
  .all(unit => !unit.is_rare && !unit.kana.iter().any(c => c.is_ascii()))
}

///|
/// ひらがなをカタカナにする。ほかの文字は変えない。
pub fn to_katakana(text : String) -> String {
  String::from_array(
    text
    .to_array()
    .map(c => {
      if c is ('ぁ'..<='ゖ') {
        (c.to_int() + 0x60).unsafe_to_char()
      } else {
        c
      }
    }),
  )
}

///|
/// カタカナをひらがなにする。ほかの文字は変えない。
pub fn to_hiragana(text : String) -> String {
  String::from_array(
    text
    .to_array()
    .map(c => {
      if c is ('ァ'..<='ヶ') {
        (c.to_int() - 0x60).unsafe_to_char()
      } else {
        c
      }
    }),
  )
}

///|
/// 位置 `at` が、かな 1 つの綴りの途中 (`k|a`) か、促音の子音の間 (`k|ka`) か。母音の前の `xn` (`xni`) は、ん でなく、x と、`n` で始まるかなとみなす。
pub fn splits_kana(symbols : ArrayView[Char], at : Int32) -> Bool {
  guard symbols.get(at - 1) is Some(before) && symbols.get(at) is Some(after) else {
    return false
  }
  if before == after && before is ('a'..<='z') && !is_vowel(before) {
    return true
  }
  for start in @cmp.maximum(at - LOOKAHEAD + 1, 0)..<at {
    let is_x = symbols[start:at + 1] == ['x', 'n'] &&
      symbols.get(at + 1).map_or(false, is_vowel)
    if !is_x && units(symbols, start).any(unit => start + unit.length > at) {
      return true
    }
  }
  false
}

///|
/// 清音・濁音・半濁音・小書きのかなの組。1 つのキーで順に替えるときの順に並べる。
pub let modifier_cycles : ReadOnlyArray[String] = [
  "かが", "きぎ", "くぐ", "けげ", "こご", "さざ", "しじ", "すず",
  "せぜ", "そぞ", "ただ", "ちぢ", "つっづ", "てで", "とど", "はばぱ",
  "ひびぴ", "ふぶぷ", "へべぺ", "ほぼぽ", "あぁ", "いぃ", "うぅゔ",
  "えぇ", "おぉ", "やゃ", "ゆゅ", "よょ", "わゎ",
]

///|
/// かなごとの、`modifier_cycles` で後ろにあるかな
let modified_table : Map[Char, ArrayView[Char]] = {
  let table = Map([])
  for cycle in modifier_cycles {
    let cycle = cycle.to_array()
    for i, c in cycle {
      table[c] = cycle[i + 1:]
    }
  }
  table
}

///|
/// 濁点・半濁点・小書きを付け忘れると、`c` になるかなすべて (`は` → ば・ぱ、`ば` → ぱ)
pub fn modified(c : Char) -> ArrayView[Char] {
  modified_table.get(c).unwrap_or([][:])
}
