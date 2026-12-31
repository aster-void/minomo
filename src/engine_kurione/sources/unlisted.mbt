///|
using @lattice {type Edge, english, is_letter, literal}

///|
/// 辞書に無い文字のコスト。小文字の英字は、ほとんどがローマ字の打ち間違いか打ちかけなので、ほかの解釈があれば負けるようにする。
const UNLISTED_LOWERCASE_COST : Int32 = 20000

///|
const UNLISTED_KANA_COST : Int32 = 12000

///|
/// 大文字・数字・記号は、ほかに解釈が無い。
pub const UNLISTED_SYMBOL_COST : Int32 = 3000

///|
/// 辞書に無い文字
pub let unlisted : @lattice.EdgeSource = @lattice.EdgeSource::in_chunk(position => {
  let { dictionary, symbols, at, .. } = position
  let parts = dictionary.unlisted()
  let edge = (length, surface, part, cost) => Edge::{
    end: at + length,
    token: { left: part, right: part, cost, surface, },
    reading: surface,
    kind: Japanese,
    ends: [at + length],
  }
  let c = symbols[at]
  let edges = @romaji.units(symbols, at).map(unit => {
    let cost = UNLISTED_KANA_COST + @lattice.spelling_cost(unit)
    edge(unit.length, unit.kana, parts.noun, cost)
  })
  match c {
    'a'..<='z' =>
      edges.push({
        ..edge(1, c.to_string(), parts.noun, UNLISTED_LOWERCASE_COST),
        kind: Letter,
      })
    'A'..<='Z' =>
      edges.push(edge(1, c.to_string(), parts.letter, UNLISTED_SYMBOL_COST))
    '0'..<='9' =>
      edges.push(edge(1, c.to_string(), parts.number, UNLISTED_SYMBOL_COST))
    // かなで届いた打鍵は、ローマ字の打鍵と同じく `units` だけで読む
    'ぁ'..<='ゖ' | 'ァ'..<='ヺ' | 'ー' => ()
    _ => edges.push(edge(1, c.to_string(), parts.symbol, UNLISTED_SYMBOL_COST))
  }
  if @romaji.is_pending(symbols, at) {
    // 打ちかけのローマ字の有無で、その前の変換が変わらないように、文末と同じ扱いにする
    edges.push({
      ..edge(
        symbols.length() - at,
        String::from_array(symbols[at:]),
        @dictionary.boundary,
        UNLISTED_LOWERCASE_COST,
      ),
      kind: Pending,
      ends: Array::makei(symbols.length() - at, i => at + i + 1),
    })
  }
  let edges = edges.filter(edge => {
    !(edge.kind is Japanese && position.is_path_part(edge.end))
  })
  // 打ちかけのローマ字かどうかを決めるために、続きのかなの綴りを読む
  (edges, at + @romaji.LOOKAHEAD)
})
