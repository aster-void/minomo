///|
/// ほかの英単語の前に付けて、新しい語を作る綴り。一覧に無い語 (`premade`・`pre-made`) も英単語とみなすために使う。
let prefixes : ReadOnlyArray[String] = [
  "anti", "auto", "co", "counter", "cross", "de", "dis", "hyper", "inter", "macro",
  "mega", "meta", "micro", "mid", "mini", "mis", "multi", "non", "over", "post",
  "pre", "pro", "pseudo", "re", "self", "semi", "sub", "super", "trans", "ultra",
  "un", "under",
]

///|
/// 接頭辞に `-` を挟まずに続ける語の、最小の長さ
const STEM_LETTERS : Int32 = 4

///|
/// `at` から始まる `prefixes` の綴りの終わりすべて
pub fn prefix_ends(symbols : ArrayView[Char], at : Int32) -> Array[Int32] {
  prefixes
  .iter()
  .filter(prefix => {
    at + prefix.length() <= symbols.length() &&
    prefix
    .iter()
    .zip(symbols[at:].iter())
    .all(pair => pair.0 == pair.1.to_ascii_lowercase())
  })
  .map(prefix => at + prefix.length())
  .to_array()
}

///|
/// 一覧に複数形が無い語の、複数形の `s` の終わり。`する` などの `s` は除く。
fn plural_end(symbols : ArrayView[Char], end : Int32) -> Int32? {
  if symbols.get(end) is Some('s') &&
    symbols[end - 1] != 's' &&
    !@romaji.splits_kana(symbols, end + 1) {
    Some(end + 1)
  } else {
    None
  }
}

///|
/// `at` から始まる一覧の英単語と、その複数形の終わりすべて。日本語の打鍵には混ぜない語 (`made`) も含む。
pub fn stem_ends(
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  at : Int32,
) -> Array[Int32] {
  let ends = []
  for root in [dictionary.english(), dictionary.common_english()] {
    let mut prefix = root
    for end = at; prefix is Some(p); end = end + 1 {
      if end > at && !(dictionary.tokens(p) is []) {
        ends.push(end)
        if plural_end(symbols, end) is Some(end) {
          ends.push(end)
        }
      }
      prefix = if is_letter(symbols.get(end)) {
        dictionary.advance(p, symbols[end].to_ascii_lowercase())
      } else {
        None
      }
    }
  }
  ends
}

///|
/// `at` から始まる、接頭辞と一覧の語をつないだ語 (`premade`) の終わりすべて。`stems` は、接頭辞の終わり。
/// かなとしても読める接頭辞 (`re`・`de`) は、前の日本語の一部のことが多いので、`-` を挟むときだけ接頭辞とみなす。
pub fn prefixed_ends(
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  at : Int32,
  stems : Array[Int32],
) -> Array[Int32] {
  stems
  .iter()
  .filter(stem => !@romaji.is_kana(symbols[at:stem]))
  .flat_map(stem => {
    stem_ends(dictionary, symbols, stem)
    .iter()
    .filter(end => end - stem >= STEM_LETTERS)
  })
  .to_array()
}

///|
/// `at` から始まる、接頭辞の付いた語 (`premade`) と、英単語を `-` でつないだ語 (`made-up`・打ちかけの `pre-`) すべて。
/// ローマ字として読める綴り (`no-to`) は含まない。
pub let formed : @lattice.EdgeSource = EdgeSource(position => {
  let { dictionary, symbols, at, .. } = position
  if !is_letter(symbols.get(at)) || @romaji.splits_kana(symbols, at) {
    return []
  }
  let found = Set([])
  let parts = [at]
  while parts.pop() is Some(part) {
    let stems = stem_ends(dictionary, symbols, part)
    let prefixes = prefix_ends(symbols, part)
    let prefixed = prefixed_ends(dictionary, symbols, part, prefixes)
    for end in [..stems, ..prefixed, ..prefixes] {
      if symbols.get(end) == Some('-') {
        if end + 1 == symbols.length() {
          found.insert(end + 1)
        } else {
          parts.push(end + 1)
        }
      }
    }
    // 1 つの一覧の語は `listed_edges` が扱う
    for end in (if part == at { prefixed } else { [..stems, ..prefixed] }) {
      found.insert(end)
    }
  }
  let edges = []
  for end in found {
    let edge = literal(dictionary, symbols, at, end)
    // `made-in` の後の `no`
    let is_before_n = symbols[end - 1] == 'n' && symbols.get(end) == Some('n')
    if (is_before_n || !@romaji.splits_kana(symbols, end)) &&
      !@romaji.is_kana(symbols[at:end]) &&
      // 続きの打鍵で日本語の語になる綴り (`no-top` → ノートパソコン)
      (
        end < symbols.length() ||
        edge.token.cost < position.japanese.force().lowest
      ) {
      edges.push(edge)
    }
  }
  edges
})
