///|
/// 漢数字を算用数字にする。万以上の位は漢字のまま残す (`一万五千` → 1万5000)。
/// 位の無い数字の並びは、`〇` を含むとき (`三〇二`) だけ数とみなす。`二三人` は 2 人か 3 人なので、None を返す。
fn to_arabic(kanji : String) -> String? {
  let out = StringBuilder()
  let digits = "〇一二三四五六七八九".to_array()
  let units : Map[Char, Int32] = { '十': 10, '百': 100, '千': 1000 }
  let is_positional = kanji.contains_char('〇')
  // 万より下の、位の決まった数と、位の決まっていない数字
  let mut sum = 0
  let mut digit = None
  for c in kanji {
    if digits.search(c) is Some(n) {
      if is_positional {
        out.write_object(n)
        continue
      }
      guard digit is None else { return None }
      digit = Some(n)
    } else {
      guard !is_positional else { return None }
      if units.get(c) is Some(unit) {
        sum += digit.unwrap_or(1) * unit
      } else {
        let n = sum + digit.unwrap_or(0)
        guard n > 0 else { return None }
        out..write_object(n).write_char(c)
        sum = 0
      }
      digit = None
    }
  }
  let rest = sum + digit.unwrap_or(0)
  if rest > 0 {
    out.write_object(rest)
  }
  Some(out.to_string())
}

///|
/// 助数詞の付いた漢数字を、すべて算用数字にした変換。無ければ None。コストは変えない。
fn Path::with_arabic_numerals(
  self : Path,
  dictionary : @dictionary.Dictionary,
) -> Path? {
  let words = self.words.to_array()
  let numerals = words.map(word => {
    guard word.kind is (Japanese | Corrected) else { None }
    dictionary.numeral(word.reading, word.token.surface)
  })
  let is_kanji_digit = c => {
    "〇一二三四五六七八九十百千万億兆".contains_char(c)
  }
  let mut is_changed = false
  let mut start = 0
  while start < words.length() {
    let mut end = start
    while numerals.get(end) is Some(Some(Number)) {
      end += 1
    }
    let is_counted = match numerals.get(end) {
      Some(Some(Counted)) => true
      Some(Some(Counter)) => end > start
      _ => false
    }
    // `数十人`・`何百枚` は、算用数字で書かない
    let is_vague = start > 0 &&
      words[start - 1].token.surface is ([.., '何'] | [.., '数'])
    if is_counted && !is_vague {
      let text = words[start:end + 1].iter().map(w => w.token.surface).join("")
      let chars = text.to_array()
      let length = chars
        .search_by(c => !is_kanji_digit(c))
        .unwrap_or(chars.length())
      if to_arabic(String::from_array(chars[:length])) is Some(arabic) {
        // 1 語目に、数と助数詞の全体を持たせる
        for i in start..<=end {
          let surface = if i == start {
            arabic + String::from_array(chars[length:])
          } else {
            ""
          }
          words[i] = { ..words[i], token: { ..words[i].token, surface, }, }
        }
        is_changed = true
      }
    }
    start = end + 1
  }
  guard is_changed else { return None }
  Some({
    ..self,
    text: words.iter().map(word => word.token.surface).join(""),
    words: words
    .iter()
    .fold(init=Start, (previous, word) => Word(word, previous~)),
  })
}
