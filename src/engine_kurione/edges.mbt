///|
using @lattice {type Edge, english, literal, text}

///|
using @chars {is_letter}

///|
/// 日本語を含む区間の語を出すルール
let sources : ReadOnlyArray[@lattice.EdgeSource] = [
  @sources.unlisted, @sources.spellings, @sources.japanese, @sources.listed, @sources.unfinished,
  @sources.formed,
]

///|
/// 区間 `chunk` の `at` から始まる語すべて。区間の終わりを越える語は、空白を含む見出しの語 (`Claude Code`) だけ。
fn edges(
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  at : Int32,
  chunk : Chunk,
  unfinished~ : Bool,
  names~ : Bool,
) -> Array[Edge] {
  if chunk.english is Some(words) {
    let edges = chunk.english_edges(dictionary, symbols, at, words, names~)
    if words.iter().any(word => word.start == at) {
      let listed = @sources.listed_edges(dictionary, symbols, at, names~)
      edges.append(listed.filter(edge => edge.end > chunk.end))
    }
    return edges
  }
  let position = @lattice.Position::new(
    dictionary,
    symbols,
    chunk.end,
    at,
    unfinished~,
    names~,
  )
  let suffix = (@sources.suffix.0)(position)
  if !(suffix is []) {
    return suffix
  }
  sources.iter().flat_map(source => (source.0)(position).iter()).to_array()
}

///|
/// 空白。前後の区間の連接コストは、それぞれを単独で変換したときと同じになる。
fn space(at : Int32) -> Edge {
  let part = @dictionary.boundary
  { ..english(at, at + 1, " ", part, 0), kind: Space, }
}
