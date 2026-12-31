///|
/// 大文字で始まる綴りの中の、かなとして続けて読める部分の、`NAME_KANA` 文字を超えた 1 文字ごとのコスト。
/// 後ろに続く日本語まで 1 語にしない (`Fooworyousuru`)。
const LONG_KANA_COST : Int32 = 1000

///|
const NAME_KANA : Int32 = 6

///|
/// 大文字で始まり、続きがかなとして読める綴りのうち、日本語の語でもあるもの (`Isekai`) の、1 文字ごとのコスト。
/// 短い綴りの後に日本語が続く読み (`I 世界`) に優先する。
const JAPANESE_LETTER_COST : Int32 = 300

///|
/// 短い綴りは、大文字の後に日本語が続く打鍵 (`Aga` = A が) と一致しやすい。
const MIN_JAPANESE : Int32 = 5

///|
/// 珍しい語 (`茶経`) は、大文字の後に日本語が続く打鍵 (`Chakyouyou` = C は教養) と一致しやすい。
const MAX_JAPANESE_COST : Int32 = 6500

///|
/// `at` から始まる綴りを小文字にすると日本語の語になる (`Tsundere`) 位置の終わりすべて
fn japanese_ends(
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  at : Int32,
) -> Set[Int32] {
  let ends = Set([])
  let length = symbols[at:].iter().take_while(c => is_letter(Some(c))).count()
  let letters = [
    symbols[at].to_ascii_lowercase(),
    ..symbols[at + 1:at + length],
  ]
  let stack = [(0, dictionary.japanese())]
  while stack.pop() is Some((position, prefix)) {
    if dictionary.tokens(prefix).any(token => token.cost <= MAX_JAPANESE_COST) {
      ends.insert(at + position)
    }
    if position < letters.length() {
      for unit in @romaji.units(letters, position) {
        if dictionary.advance_all(prefix, unit.kana.iter()) is Some(next) {
          stack.push((position + unit.length, next))
        }
      }
    }
  }
  ends
}

///|
/// 数字の前の綴り (`utf8`) を一覧に無い英単語とみなすのは、かなとして続けて読める部分がこの長さより短いとき。前の日本語まで 1 語にしない。
const DIGIT_KANA : Int32 = 4

///|
/// `at` から始まる、綴りから英単語とわかる一覧に無い語 (`Fireship`・`foo_bar`・`v3`) と、そのために読んだ範囲の終わり。
/// 範囲は、小文字で始まる綴りでは、変数名とパスの一部かどうかのために読んだ範囲を含まない。
pub let spellings : @lattice.EdgeSource = @lattice.EdgeSource::in_chunk(position => {
  let { dictionary, symbols, at, .. } = position
  let edges = []
  let is_capitalized = symbols[at].is_ascii_uppercase()
  let japanese = if is_capitalized {
    japanese_ends(dictionary, symbols, at)
  } else {
    Set([])
  }
  // かなとして続けて読める部分の、長さと、これまでの最大
  let mut kana_end = at + 1
  let mut kana = 0
  let mut longest_kana = 0
  let mut read = at + 1
  for end = at + 1; is_letter(symbols.get(end - 1)); end = end + 1 {
    if kana_end < end {
      match @romaji.units(symbols, kana_end) {
        [unit, ..] => {
          kana_end += unit.length
          kana += unit.length
        }
        [] => {
          kana_end += 1
          kana = 0
        }
      }
      longest_kana = @cmp.maximum(longest_kana, kana)
    }
    // 型番やバージョン (`v3`・`utf8`)。`read` を短くするため、長い綴りは終わりまで読まない
    let may_have_digit = longest_kana < DIGIT_KANA
    if is_capitalized || may_have_digit {
      read = end + @romaji.LOOKAHEAD
    }
    if (is_capitalized && end - at > 1) ||
      (
        may_have_digit &&
        symbols.get(end) is Some('0'..<='9') &&
        !@romaji.is_kana(symbols[at:end]) &&
        !@romaji.splits_kana(symbols, at)
      ) ||
      @path.is_identifier(symbols, at, end) ||
      @path.is_camel_case(symbols[at:end]) {
      let edge = literal(dictionary, symbols, at, end)
      let cost = if end - at >= MIN_JAPANESE && japanese.contains(end) {
        @lattice.CAPITALIZED_COST + JAPANESE_LETTER_COST * (end - at)
      } else {
        edge.token.cost +
        LONG_KANA_COST * @cmp.maximum(longest_kana - NAME_KANA, 0)
      }
      edges.push({ ..edge, token: { ..edge.token, cost, }, })
    }
  }
  (edges, read)
})
