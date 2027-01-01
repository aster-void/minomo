///|
/// 英単語の、ローマ字として読めない書きかけのコスト。長いほど、別の語の並びが偶然に英単語の先頭と一致することは少ない。
fn unfinished_english_cost(length : Int32) -> Int32 {
  @cmp.maximum(26000 - 1500 * length, 12000)
}

///|
/// ローマ字とも読める、書きかけの英単語 (`meeti`) の、書き終えた語のコストに足すコスト。
/// 同じ位置から始まる日本語の語のほうが低コストなら、英単語の途中とみなさない (`検討shit` にしない)。
const UNFINISHED_READABLE_COST : Int32 = 4000

///|
const UNFINISHED_LETTERS : Int32 = 4

///|
/// 打っている途中の英単語 (`googl`)
pub let unfinished : @lattice.EdgeSource = EdgeSource(position => {
  let { dictionary, symbols, at, .. } = position
  let end = symbols.length()
  guard dictionary
    .english()
    .bind(root => {
      dictionary.advance_all(
        root,
        symbols[at:].iter().map(c => c.to_ascii_lowercase()),
      )
    })
    is Some(prefix) else {
    return []
  }
  let edge = cost => {
    let surface = String::from_array(symbols[at:])
    english(at, end, surface, dictionary.unlisted().noun, cost)
  }
  if !@romaji.is_readable(symbols, at) {
    [edge(unfinished_english_cost(end - at))]
  } else if position.unfinished &&
    end - at >= UNFINISHED_LETTERS &&
    dictionary.lowest_cost(prefix) is Some(cost) &&
    cost < position.japanese.force().lowest {
    [edge(cost + UNFINISHED_READABLE_COST)]
  } else {
    []
  }
})
