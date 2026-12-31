///|
using @lattice {type Edge, english, is_letter, literal, text}

///|
/// 日本語を含む区間の語を出すルール
let sources : ReadOnlyArray[@lattice.EdgeSource] = [
  @sources.suffix, @sources.unlisted, @sources.spellings, @sources.japanese, @sources.listed,
  @sources.unfinished, @sources.formed,
]

///|
/// 区間 `chunk` の `at` から始まる語すべてと、そのために読んだ範囲の終わり。範囲より後ろの記号が変わっても、結果は変わらない。
/// 区間の終わりを越える語は、空白を含む見出しの語 (`Claude Code`) だけ。
fn edges(
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  at : Int32,
  chunk : Chunk,
  unfinished~ : Bool,
  names~ : Bool,
) -> (Array[Edge], Int32) {
  if chunk.english is Some(words) {
    let edges = chunk.english_edges(dictionary, symbols, at, words, names~)
    let mut read = at + 1
    if words.iter().any(word => word.start == at) {
      let (names, names_read) = @sources.listed_edges(
        dictionary,
        symbols,
        at,
        names~,
      )
      edges.append(names.filter(edge => edge.end > chunk.end))
      read = names_read
    }
    return (edges, read)
  }
  let position = @lattice.Position::new(
    dictionary,
    symbols[:chunk.end],
    at,
    unfinished=unfinished && chunk.end == symbols.length(),
    names~,
  )
  @lattice.find_all(sources[:], position, symbols)
}

///|
/// 空白。前後の区間の連接コストは、それぞれを単独で変換したときと同じになる。
fn space(at : Int32) -> Edge {
  let part = @dictionary.boundary
  { ..english(at, at + 1, " ", part, 0), kind: Space, }
}
