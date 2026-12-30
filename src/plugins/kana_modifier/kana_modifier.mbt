///|
/// 押すたびに、次の文字に替える。最後の文字の次は、最初の文字に戻る。
let cycles : ReadOnlyArray[String] = [
  "かが", "きぎ", "くぐ", "けげ", "こご", "さざ", "しじ", "すず",
  "せぜ", "そぞ", "ただ", "ちぢ", "つっづ", "てで", "とど", "はばぱ",
  "ひびぴ", "ふぶぷ", "へべぺ", "ほぼぽ", "あぁ", "いぃ", "うぅゔ",
  "えぇ", "おぉ", "やゃ", "ゆゅ", "よょ", "わゎ",
]

///|
/// フリック入力の「゛゜小」。直前に打ったかなを、濁音・半濁音・小書きのかなに替える (は → ば → ぱ → は)。
pub let modify : @key_bindings.Action = @key_bindings.replace_command(event => {
  let last = event.raw.bind(raw => raw.iter().last()).unwrap_or('゛')
  Some(ReplaceLast(next(last)))
})

///|
/// フリック入力の「゛゜小」の右フリック。直前のかなを半濁音にする (は・ば → ぱ)。半濁音が無いかなは、そのまま
pub let semivoice : @key_bindings.Action = @key_bindings.replace_command(event => {
  let last = event.raw.bind(raw => raw.iter().last()).unwrap_or('゜')
  Some(ReplaceLast(semivoiced(last)))
})

///|
fn semivoiced(c : Char) -> Char {
  for cycle in cycles {
    let chars = cycle.to_array()
    if chars.length() == 3 && "はひふへほ".contains_char(chars[0]) {
      if chars.search(c) is Some(_) {
        return chars[2]
      }
    }
  }
  c
}

///|
/// 替えるものが無ければ `c`
fn next(c : Char) -> Char {
  for cycle in cycles {
    let chars = cycle.to_array()
    if chars.search(c) is Some(i) {
      return chars[(i + 1) % chars.length()]
    }
  }
  c
}
