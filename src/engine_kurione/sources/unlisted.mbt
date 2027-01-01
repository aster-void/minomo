///|
using @lattice {type Edge, type Kind, english, literal}

///|
using @chars {is_letter}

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
pub let unlisted : @lattice.EdgeSource = EdgeSource(position => {
  let { dictionary, symbols, at, .. } = position
  let parts = dictionary.unlisted()
  let edge = (length, surface, part, cost, kind) => Edge::{
    end: at + length,
    token: { left: part, right: part, cost, surface, },
    reading: surface,
    kind,
    correction: Typed,
    ends: [at + length],
  }
  let c = symbols[at]
  let kana = @romaji.units(symbols, at).map(unit => {
    let cost = UNLISTED_KANA_COST + @lattice.spelling_cost(unit)
    edge(unit.length, unit.kana, parts.noun, cost, Kind::Japanese)
  })
  let edges = kana.filter(edge => !position.is_path_part(edge.end))
  let symbol = part => {
    edge(1, c.to_string(), part, UNLISTED_SYMBOL_COST, Symbol)
  }
  match c {
    'a'..<='z' => {
      let noun = parts.noun
      edges.push(edge(1, c.to_string(), noun, UNLISTED_LOWERCASE_COST, Letter))
    }
    'A'..<='Z' => edges.push(symbol(parts.letter))
    '0'..<='9' => edges.push(symbol(parts.number))
    // かなで届いた打鍵は、ローマ字の打鍵と同じく `units` だけで読む
    _ if @chars.is_kana(c) => ()
    _ => edges.push(symbol(parts.symbol))
  }
  if @romaji.is_pending(symbols, at) {
    // 打ちかけのローマ字の有無で、その前の変換が変わらないように、文末と同じ扱いにする
    edges.push({
      ..edge(
        symbols.length() - at,
        String::from_array(symbols[at:]),
        @dictionary.boundary,
        UNLISTED_LOWERCASE_COST,
        Pending,
      ),
      ends: Array::makei(symbols.length() - at, i => at + i + 1),
    })
  }
  edges
})
