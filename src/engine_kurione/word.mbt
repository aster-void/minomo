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
/// 語の終わりの位置と、それを求めるために読んだ範囲の終わり
priv struct Ends {
  ends : Array[Int32]
  mut read : Int32
}

///|
/// `at` から始まる `prefixes` の綴りの終わりすべて
fn prefix_ends(symbols : ArrayView[Char], at : Int32) -> Ends {
  let found = { ends: [], read: at + 1, }
  for prefix in prefixes {
    let same = prefix
      .iter()
      .zip(symbols[at:].iter())
      .take_while(pair => pair.0 == pair.1.to_ascii_lowercase())
      .count()
    found.read = @cmp.maximum(found.read, at + same + 1)
    if same == prefix.length() {
      found.ends.push(at + same)
    }
  }
  found
}

///|
/// 一覧に複数形が無い語の、複数形の `s` の終わり。`する` などの `s` は除く。`end + 1 + @romaji.LOOKAHEAD` までを読む。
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
fn stem_ends(
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  at : Int32,
) -> Ends {
  let found = { ends: [], read: at + 1, }
  for root in [dictionary.english(), dictionary.common_english()] {
    let mut prefix = root
    for end = at; prefix is Some(p); end = end + 1 {
      found.read = @cmp.maximum(found.read, end + 1)
      if end > at && !(dictionary.tokens(p) is []) {
        found.ends.push(end)
        if symbols.get(end) is Some('s') {
          found.read = @cmp.maximum(found.read, end + 1 + @romaji.LOOKAHEAD)
        }
        if plural_end(symbols, end) is Some(end) {
          found.ends.push(end)
        }
      }
      prefix = if is_letter(symbols.get(end)) {
        dictionary.advance(p, symbols[end].to_ascii_lowercase())
      } else {
        None
      }
    }
  }
  found
}

///|
/// `at` から始まる、接頭辞と一覧の語をつないだ語 (`premade`) の終わりすべて。`stems` は、接頭辞の終わり。
/// かなとしても読める接頭辞 (`re`・`de`) は、前の日本語の一部のことが多いので、`-` を挟むときだけ接頭辞とみなす。
fn prefixed_ends(
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  at : Int32,
  stems : Ends,
) -> Ends {
  let found = { ends: [], read: stems.read, }
  for stem in stems.ends {
    if !@romaji.is_kana(symbols[at:stem]) {
      let { ends, read, } = stem_ends(dictionary, symbols, stem)
      found.read = @cmp.maximum(found.read, read)
      found.ends.append(ends.filter(end => end - stem >= STEM_LETTERS))
    }
  }
  found
}

///|
/// `at` から始まる、接頭辞の付いた語 (`premade`) と、英単語を `-` でつないだ語 (`made-up`・打ちかけの `pre-`) すべて。
/// ローマ字として読める綴り (`no-to`) は含まない。
/// 2 つ目は、そのために読んだ範囲の終わり。`japanese` は、`at` から始まり、記号列の末尾まで続く日本語の語の、最小のコスト。
fn formed_words(
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  at : Int32,
  japanese : Int32,
) -> (Array[Edge], Int32) {
  let mut read = at + @romaji.LOOKAHEAD
  if !is_letter(symbols.get(at)) || @romaji.splits_kana(symbols, at) {
    return ([], read)
  }
  let found = Set([])
  let parts = [at]
  while parts.pop() is Some(part) {
    let stems = stem_ends(dictionary, symbols, part)
    let prefixes = prefix_ends(symbols, part)
    let prefixed = prefixed_ends(dictionary, symbols, part, prefixes)
    read = @cmp.maximum(read, @cmp.maximum(stems.read, prefixed.read))
    for end in [..stems.ends, ..prefixed.ends, ..prefixes.ends] {
      if symbols.get(end) == Some('-') {
        if end + 1 == symbols.length() {
          found.insert(end + 1)
        } else {
          parts.push(end + 1)
        }
      }
    }
    // 1 つの一覧の語は `listed_edges` が扱う
    for
      end in (if part == at {
        prefixed.ends
      } else {
        [..stems.ends, ..prefixed.ends]
      }) {
      found.insert(end)
    }
  }
  let edges = []
  for end in found {
    read = @cmp.maximum(read, end + @romaji.LOOKAHEAD)
    let edge = literal(dictionary, symbols, at, end)
    // `made-in` の後の `no`
    let is_before_n = symbols[end - 1] == 'n' && symbols.get(end) == Some('n')
    if (is_before_n || !@romaji.splits_kana(symbols, end)) &&
      !@romaji.is_kana(symbols[at:end]) &&
      // 続きの打鍵で日本語の語になる綴り (`no-top` → ノートパソコン)
      (end < symbols.length() || edge.token.cost < japanese) {
      edges.push(edge)
    }
  }
  (edges, read)
}
