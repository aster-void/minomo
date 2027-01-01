///|
/// `at` から始まる一覧の英単語。空白を含む見出しの語は、空白を越える。
pub fn listed_edges(
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  at : Int32,
  names~ : Bool,
) -> Array[Edge] {
  let edges = []
  let mut prefix = dictionary.english()
  for end = at; prefix is Some(p); end = end + 1 {
    for token in dictionary.tokens(p) {
      let surface = if !names || @path.is_identifier(symbols, at, end) {
        String::from_array(symbols[at:end])
      } else {
        as_typed(token.surface, symbols[at:end])
      }
      edges.push({
        ..english(at, end, surface, token.left, token.cost),
        token: { ..token, surface, },
      })
      if end > at &&
        !symbols[at:end].contains(' ') &&
        !token.surface.iter().any(c => c.is_ascii_uppercase()) &&
        plural_end(symbols, end) is Some(plural) {
        let surface = String::from_array(symbols[at:plural])
        let cost = token.cost + PLURAL_COST
        edges.push(english(at, plural, surface, token.left, cost))
      }
    }
    prefix = if end < symbols.length() {
      dictionary.advance(p, symbols[end].to_ascii_lowercase())
    } else {
      None
    }
  }
  edges
}

///|
/// 一覧の英単語。空白を含む見出しの語は、区間の終わりを越える。
pub let listed : @lattice.EdgeSource = EdgeSource(position => {
  let { dictionary, whole, at, names, .. } = position
  listed_edges(dictionary, whole, at, names~)
})

///|
/// 一覧に無い複数形 (`fixups`) の、元の語のコストに足すコスト
const PLURAL_COST : Int32 = 1000

///|
/// 小文字だけの語は、大文字で打鍵された文字を大文字にする (`Open`)。大文字を含む語の表記は、打鍵によらず一覧のとおり。
/// `Quizlet` の `zl` のように、打鍵が記号に置き換わる語は、文字が対応しないので一覧のとおりにする。
/// 空白を含む打鍵の中の、大文字で打鍵された語は、打鍵のとおりにする (`CLAUDE code` → CLAUDE Code)。
pub fn as_typed(surface : String, typed : ArrayView[Char]) -> String {
  if typed.contains(' ') {
    let words = String::from_array(typed).split(" ").to_array()
    return surface
      .split(" ")
      .mapi((i, word) => {
        if words[i].iter().any(c => c.is_ascii_uppercase()) {
          words[i]
        } else {
          word
        }
      })
      .join(" ")
  }
  if surface.length() != typed.length() ||
    surface.iter().any(c => c.is_ascii_uppercase()) {
    return surface
  }
  let out = StringBuilder()
  for i, c in surface.to_array() {
    out.write_char(if typed[i].is_ascii_uppercase() { typed[i] } else { c })
  }
  out.to_string()
}

///|
/// `at` の `.` から始まる拡張子か TLD と、それより長い英単語 (`foo.component`)。後ろに続くローマ字が、拡張子の一部にならないように、`at` から始まるほかの語は使わない。
pub let suffix : @lattice.EdgeSource = EdgeSource(position => {
  let { dictionary, symbols, at, .. } = position
  guard symbols[at] == '.' && @path.name_end(symbols, at) is Some(end) else {
    return []
  }
  // 英単語とみなすと、前の英単語と区切れなくなる
  let suffix = end => {
    ..literal(dictionary, symbols, at, end),
    kind: Japanese,
  }
  [
    suffix(end),
    ..listed_edges(dictionary, symbols, at + 1, names=false)
    .iter()
    .filter(word => word.end > end)
    .map(word => suffix(word.end)),
  ]
})
