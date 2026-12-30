///|
/// 空白で区切った記号列の 1 つの区間
priv struct Chunk {
  start : Int32
  /// 次の空白の位置か、記号列の長さ
  end : Int32
  /// 英単語・数字・記号だけの区間なら、その英単語。日本語を含むか、空白を含まず、英語の文の続きでもない打鍵の区間なら None
  english : Array[SpacedWord]?
  /// 普通の英単語でもある名前 (`notion`) を、打鍵のままにするか
  mut keeps_common : Bool
  /// 日本語と英単語の、打ち間違いを直す範囲の終わり。英単語だけの区間では、どちらも `start`
  typos_ends : (Int32, Int32)
}

///|
/// 英単語だけの区間の中の英単語
#derive(Eq)
priv struct SpacedWord {
  start : Int32
  end : Int32
  /// 一覧の表記。打ちかけの語と短縮形 (`don't`) は None
  listed : String?
  /// 固有名詞でない、小文字で書く語でもあるか (`notion`)
  is_common : Bool
  /// `unfinished` でなければ英単語とみなさない語か
  is_unfinished : Bool
}

///|
/// 英単語に続く、アポストロフィの後ろの綴り
let contractions : ReadOnlyArray[String] = [
  "s", "t", "re", "ve", "ll", "d", "m",
]

///|
/// 途中結果を引き継げるか。日本語を含む区間の終わりが変わったときに引き継げる範囲は、`Column` の `read` が決める。
fn Chunk::is_same(self : Chunk, other : Chunk) -> Bool {
  self.start == other.start &&
  self.english == other.english &&
  self.keeps_common == other.keeps_common
}

///|
/// 打ち終えた英単語の区間か。記号だけの区間 (`->`) は含まない。
fn Chunk::is_english_word(self : Chunk) -> Bool {
  self.english is Some([_, ..] as words) &&
  words.iter().all(word => !word.is_unfinished)
}

///|
/// 記号列を空白で区切る。`known` は、先頭の `same` 文字が同じ記号列の結果。`in_english` は、英語の文の続きとみなすか。
fn chunks(
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  known : Array[Chunk],
  same : Int32,
  unfinished~ : Bool,
  in_english~ : Bool,
) -> Array[Chunk] {
  let chunks = []
  let may_be_english = in_english || symbols.contains(' ')
  for start = 0; start <= symbols.length(); {
    let end = chunk_end(symbols, start)
    let known = known.get(chunks.length())
    let english = if !may_be_english {
      None
    } else if known is Some(known) && known.end == end && end < same {
      known.english
    } else {
      english_words(
        dictionary,
        symbols[:end],
        start,
        unfinished=unfinished && end == symbols.length(),
      )
    }
    let typos_ends = if english is Some(_) {
      (start, start)
    } else {
      let (typos, english) = typos_ends(symbols[start:end], unfinished~)
      (start + typos, start + english)
    }
    chunks.push({ start, end, english, keeps_common: false, typos_ends, })
    continue end + 1
  }
  let is_empty = (chunk : Chunk) => chunk.start == chunk.end
  let is_alone = chunks.iter().filter(chunk => !is_empty(chunk)).count() == 1
  for i, chunk in chunks {
    let is_english = i => chunks.get(i) is Some(c) && c.is_english_word()
    // 日本語を含む区間の変換は、隣の区間によらない
    chunk.keeps_common = chunk.english is Some(_) &&
      (
        (i == 0 && in_english) ||
        is_english(i - 1) ||
        is_english(i + 1) ||
        // `make` だけでは、名前か、英語の文の書き出しかが決まらない。空白を打つ前から名前と表示している綴り (`slack`) は変えない
        (is_alone && @romaji.is_readable(symbols[:chunk.end], chunk.start))
      )
  }
  chunks
}

///|
/// `at` から後ろで最初の空白の位置。無ければ記号列の長さ
fn chunk_end(symbols : ArrayView[Char], at : Int32) -> Int32 {
  let mut end = at
  while end < symbols.length() && symbols[end] != ' ' {
    end += 1
  }
  end
}

///|
/// `at` から末尾までが英単語・数字・記号だけなら、その英単語。日本語とも読める綴り (`make`) も英単語とみなす。
/// `unfinished` なら、末尾の打ちかけの英単語も含む。
fn english_words(
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  at : Int32,
  unfinished~ : Bool,
) -> Array[SpacedWord]? {
  let words = []
  let mut at = at
  while at < symbols.length() {
    let c = symbols[at]
    let word = spaced_word(dictionary, symbols, at, unfinished~)
    if word is Some(word) {
      words.push(word)
      at = word.end
      // 所有格と短縮形 (`github's`・`I'm`)
      if contraction_end(symbols, at, unfinished~) is Some(end) {
        at = end
      }
    } else if is_letter(Some(c)) ||
      @english.is_japanese(c) ||
      c is ('゛' | '゜' | '\\') {
      // `\` に続く綴りは、打ちかけの記号の名前
      return None
    } else {
      at += 1
    }
  }
  Some(words)
}

///|
/// `at` から始まり、後ろに英字が続かない、最長の英単語
fn spaced_word(
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  at : Int32,
  unfinished~ : Bool,
) -> SpacedWord? {
  let mut found : SpacedWord? = None
  let mut is_prefix = false
  for
    entry in [
      (dictionary.english(), false),
      (dictionary.common_english(), true),
    ] {
    let (root, is_common) = entry
    let mut prefix = root
    for end = at; prefix is Some(p); end = end + 1 {
      if !is_letter(symbols.get(end)) &&
        dictionary.tokens(p) is [{ surface, .. }, ..] {
        match found {
          Some(word) if word.end == end => found = Some({ ..word, is_common, })
          Some(word) if word.end > end => ()
          _ =>
            found = Some({
              start: at,
              end,
              listed: Some(surface),
              is_common,
              is_unfinished: false,
            })
        }
      }
      if end == symbols.length() {
        is_prefix = end > at
        break
      }
      prefix = dictionary.advance(p, symbols[end].to_ascii_lowercase())
    }
  }
  if found is Some(_) || !is_letter(symbols.get(at)) {
    return found
  }
  let mut end = at
  while is_letter(symbols.get(end)) {
    end += 1
  }
  let word = is_unfinished => {
    Some(SpacedWord::{
      start: at,
      end,
      listed: None,
      is_common: true,
      is_unfinished,
    })
  }
  let prefixes = prefix_ends(symbols, at)
  if symbols[at:end] is ['I' | 'i'] ||
    stem_ends(dictionary, symbols, at).ends.contains(end) ||
    prefixed_ends(dictionary, symbols, at, prefixes).ends.contains(end) ||
    (symbols.get(end) == Some('-') && prefixes.ends.contains(end)) {
    return word(false)
  }
  // `wasn't` の `wasn`
  let is_negated = symbols[end - 1] is 'n' &&
    end - at > 2 &&
    spaced_word(dictionary, symbols[:end - 1], at, unfinished=false)
    is Some({ end: stem_end, .. }) &&
    stem_end == end - 1
  if is_negated &&
    symbols.get(end) == Some('\'') &&
    symbols.get(end + 1) is Some('t') &&
    !is_letter(symbols.get(end + 2)) {
    word(false)
  } else if unfinished &&
    (
      is_prefix ||
      (
        is_negated &&
        (
          end == symbols.length() ||
          (end + 1 == symbols.length() && symbols[end] == '\'')
        )
      )
    ) {
    word(true)
  } else {
    None
  }
}

///|
/// `at` の `'` から始まる短縮形の終わり
fn contraction_end(
  symbols : ArrayView[Char],
  at : Int32,
  unfinished~ : Bool,
) -> Int32? {
  guard symbols.get(at) == Some('\'') else { return None }
  let mut end = at + 1
  while is_letter(symbols.get(end)) {
    end += 1
  }
  let spelling = String::from_array(symbols[at + 1:end]).to_lower()
  let is_contraction = contractions
    .iter()
    .any(c => {
      c == spelling ||
      (unfinished && end == symbols.length() && c.has_prefix(spelling))
    })
  if is_contraction {
    Some(end)
  } else {
    None
  }
}

///|
/// 英単語だけの区間の、`at` から始まる語。区間の全体を英単語とみなすので、日本語の語は含まない。
fn Chunk::english_edges(
  self : Chunk,
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  at : Int32,
  words : Array[SpacedWord],
  names~ : Bool,
) -> Array[Edge] {
  let word = match
    words.iter().find_first(word => at >= word.start && at < word.end) {
    Some(word) if at == word.start => word
    // 語の途中から始まる語は無い
    Some(_) => return []
    None => {
      let parts = dictionary.unlisted()
      let part = if symbols[at].is_ascii_digit() {
        parts.number
      } else {
        parts.symbol
      }
      let surface = symbols[at].to_string()
      let edge = english(at, at + 1, surface, part, UNLISTED_SYMBOL_COST)
      return [{ ..edge, kind: Japanese, }]
    }
  }
  let typed = symbols[at:word.end]
  let as_typed = String::from_array(typed)
  // `github.com`・`claude-code`・`/github` のような綴りの一部は、一覧の表記にしない
  let is_whole = words.length() == 1 &&
    symbols[self.start:at]
    .iter()
    .all(c => c is ('(' | '[' | '{' | '<' | '"' | '\'' | '「' | '『'))
  let listed = match word.listed {
    Some(listed) if names &&
      is_whole &&
      !typed.iter().any(c => c.is_ascii_uppercase()) => listed
    _ => as_typed
  }
  let noun = dictionary.unlisted().noun
  let (first, second) = if word.is_common && self.keeps_common {
    (as_typed, listed)
  } else {
    (listed, as_typed)
  }
  let edges = [english(at, word.end, first, noun, SPACED_COST)]
  if second != first {
    let cost = SPACED_COST + OTHER_SPELLING_COST
    edges.push(english(at, word.end, second, noun, cost))
  }
  edges
}

///|
/// 英単語だけの区間の語のコスト。ほかの解釈と比べないので、空白を含む見出しの語 (`Claude Code`) が、2 語に区切るより低コストになればよい。
const SPACED_COST : Int32 = 4000

///|
/// 英単語だけの区間の、優先しない表記 (英文の中の `Notion`) に足すコスト。採点しない候補になるように、`COST_GAP` より大きくする。
const OTHER_SPELLING_COST : Int32 = 5000

///|
/// 直前の `run` の記号列の位置 `at` が、英単語だけの区間にあるか
fn Search::is_english(self : Search, at : Int32) -> Bool {
  self.chunks.any(chunk => {
    chunk.start <= at && at < chunk.end && chunk.english is Some(_)
  })
}

///|
/// 直前の `run` の記号列の、英単語だけの区間のほかを、かなにしたもの
fn Search::kana(self : Search) -> String {
  self.chunks
  .map(chunk => {
    let symbols = self.symbols[chunk.start:chunk.end]
    if chunk.english is Some(_) {
      String::from_array(symbols)
    } else {
      @romaji.to_kana(symbols)
    }
  })
  .join(" ")
}

///|
/// 直前の `run` か `correct` の結果 `paths` の語のうち、zenz に採点させる語と、その左文脈。
///
/// 先頭と末尾の、英単語だけの区間の並びは、どの変換でも同じなので採点しない。先頭の並びは左文脈に加え、末尾の並びは除く。
/// 除かないと、英語の文を打つ間も、日本語を含む区間の採点をやり直す。
fn Search::scored_words(
  self : Search,
  paths : Array[Path],
) -> (String, Array[ArrayView[Edge]]) {
  let words = paths.map(path => path.words.to_array()[:])
  let japanese = self.chunks.filter(chunk => chunk.english is None)
  guard japanese is [first, ..] && japanese.last() is Some(last) else {
    return (self.left, words)
  }
  let (left, words) = match split_at(words, first.start) {
    Some((before, words)) if is_same_text(before) =>
      ("\{self.left}\{text(before[0])}", words)
    _ => (self.left, words)
  }
  match split_at(words, last.end) {
    Some((words, after)) if is_same_text(after) => (left, words)
    _ => (left, words)
  }
}

///|
/// 語の列それぞれを、位置 `at` の前後に分ける。`at` をまたぐ語か、`at` より前で終わる列があれば None
fn split_at(
  paths : Array[ArrayView[Edge]],
  at : Int32,
) -> (Array[ArrayView[Edge]], Array[ArrayView[Edge]])? {
  let before = []
  let after = []
  for words in paths {
    let i = if at == 0 {
      0
    } else {
      guard words.search_by(word => word.end == at) is Some(i) else {
        return None
      }
      i + 1
    }
    before.push(words[:i])
    after.push(words[i:])
  }
  Some((before, after))
}

///|
fn text(words : ArrayView[Edge]) -> String {
  words.iter().map(word => word.token.surface).join("")
}

///|
fn is_same_text(paths : Array[ArrayView[Edge]]) -> Bool {
  paths.iter().all(words => text(words) == text(paths[0]))
}
