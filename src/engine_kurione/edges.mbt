///|
/// 辞書に無い文字のコスト。小文字の英字は、ほとんどがローマ字の打ち間違いか打ちかけなので、ほかの解釈があれば負けるようにする。
const UNLISTED_LOWERCASE_COST : Int32 = 20000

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
const UNLISTED_KANA_COST : Int32 = 12000

///|
/// 使う人が少ない綴り (`ca`) で読む、かな 1 つのコスト。
/// 2500 以下では、文の中の `cafe`・`camera` がカタカナになる。上げるほど、この綴りで打つ人の変換が英単語になる。
const RARE_SPELLING_COST : Int32 = 4000

///|
/// 大文字・数字・記号は、ほかに解釈が無い。
const UNLISTED_SYMBOL_COST : Int32 = 3000

///|
/// 一覧に無い、大文字で始まる綴りと変数名など (`foo_bar`・`camelCase`) のコスト。一覧の語より高くし、短い綴りの後に日本語が続く読みと比べられるように長さに比例させる。
const CAPITALIZED_COST : Int32 = 4000

///|
const CAPITALIZED_LETTER_COST : Int32 = 900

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
/// 濁点・半濁点・小書きの付け忘れを補った、かな 1 つのコスト。
/// `FIRST_MODIFIED_COST` を使わず、小書きを 1 つ 4000・濁音を 3500 にすると、小書きをすべて落とした 332 文の正解が 280 → 269 文、濁点も 15% 落とした 377 文の正解が 298 → 263 文に減る。
const MODIFIED_COST : Int32 = 1000

///|
/// 濁点・半濁点・小書きの付け忘れを補った変換に、補った数によらず 1 度だけ足すコスト。1 語だけの正しい打鍵を直さないようにする。
/// 2000・3000・4000 で、辞書の低コストの 3000 語のうち変換が変わる語は 33・12・5 語、濁点を 15% 落とした 159 文の正解は 110・98・81 文。2000 では `きよう` が「今日」になる。
const FIRST_MODIFIED_COST : Int32 = 3000

///|
fn spelling_cost(unit : @romaji.Kana) -> Int32 {
  if unit.is_rare {
    RARE_SPELLING_COST
  } else {
    0
  }
}

///|
fn unlisted(
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  at : Int32,
) -> Array[Edge] {
  let parts = dictionary.unlisted()
  let edge = (length, surface, part, cost) => {
    end: at + length,
    token: { left: part, right: part, cost, surface, },
    reading: surface,
    kind: Japanese,
    ends: [at + length],
  }
  let c = symbols[at]
  let edges = @romaji.units(symbols, at).map(unit => {
    let cost = UNLISTED_KANA_COST + spelling_cost(unit)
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
  edges
}

///|
/// `at` から始まる、綴りから英単語とわかる一覧に無い語 (`Fireship`・`foo_bar`・`v3`) と、そのために読んだ範囲の終わり。
/// 範囲は、小文字で始まる綴りでは、変数名とパスの一部かどうかのために読んだ範囲を含まない。
fn spellings(
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  at : Int32,
) -> (Array[Edge], Int32) {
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
        CAPITALIZED_COST + JAPANESE_LETTER_COST * (end - at)
      } else {
        edge.token.cost +
        LONG_KANA_COST * @cmp.maximum(longest_kana - NAME_KANA, 0)
      }
      edges.push({ ..edge, token: { ..edge.token, cost, }, })
    }
  }
  (edges, read)
}

///|
fn english(
  at : Int32,
  end : Int32,
  surface : String,
  part : @dictionary.PartOfSpeech,
  cost : Int32,
) -> Edge {
  {
    end,
    token: { left: part, right: part, cost, surface, },
    reading: surface,
    kind: English,
    ends: Array::makei(end - at, i => at + i + 1),
  }
}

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
      let (names, names_read) = listed_edges(dictionary, symbols, at, names~)
      edges.append(names.filter(edge => edge.end > chunk.end))
      read = names_read
    }
    return (edges, read)
  }
  let whole = symbols
  let symbols = whole[:chunk.end]
  if symbols[at] == '.' && @path.name_end(symbols, at) is Some(end) {
    return suffix_edges(dictionary, symbols, at, end)
  }
  let unfinished = unfinished && chunk.end == whole.length()
  let edges = unlisted(dictionary, symbols, at)
  let (spellings, spellings_read) = spellings(dictionary, symbols, at)
  edges.append(spellings)
  let mut read = spellings_read
  // 末尾まで打った打鍵で始まる日本語の語の、最小のコスト
  let mut japanese = @int.MAX_VALUE
  // 最後の 2 つは、綴りと補った濁点・半濁点・小書きのコスト・それを補ったかどうか
  let stack = [(at, dictionary.japanese(), "", [], 0, false)]
  while stack.pop()
        is Some((position, prefix, reading, ends, spelling, is_modified)) {
    read = @cmp.maximum(read, position + @romaji.LOOKAHEAD)
    for token in dictionary.tokens(prefix) {
      let token = { ..token, cost: token.cost + spelling, }
      let kind = if is_modified { Modified } else { Japanese }
      edges.push({ end: position, token, reading, kind, ends, })
    }
    if position > at &&
      (position == symbols.length() || @romaji.is_pending(symbols, position)) &&
      dictionary.lowest_cost(prefix) is Some(cost) {
      japanese = @cmp.minimum(japanese, cost + spelling)
    }
    if position < symbols.length() {
      let push = (length, kana : String, cost, is_modified) => {
        if dictionary.advance_all(prefix, kana.iter()) is Some(next) {
          let end = position + length
          let spelling = spelling + cost
          let ends = [..ends, end]
          stack.push((end, next, reading + kana, ends, spelling, is_modified))
        }
      }
      for unit in @romaji.units(symbols, position) {
        push(unit.length, unit.kana, spelling_cost(unit), is_modified)
      }
      for kana in @romaji.modified(symbols[position]) {
        push(1, kana.to_string(), MODIFIED_COST, true)
      }
      // 名前の中の区切り (`ミ＝ゴ`)。`a=b` を日本語として読めるとみなさないように、`units` には含めない
      if symbols[position] == '=' {
        push(1, "=", 0, is_modified)
      }
    }
  }
  // 空白で終わる区間の終わりは、続きを打っても変わらない
  if chunk.end < whole.length() {
    read = @cmp.minimum(read, chunk.end + 1)
  }
  let (listed, listed_read) = listed_edges(dictionary, whole, at, names~)
  edges.append(listed)
  read = @cmp.maximum(read, listed_read)
  // 打っている途中の英単語 (`googl`)
  let typed = symbols[at:].iter().map(c => c.to_ascii_lowercase())
  if dictionary.english() is Some(root) &&
    dictionary.advance_all(root, typed) is Some(p) {
    let end = symbols.length()
    let surface = String::from_array(symbols[at:])
    let noun = dictionary.unlisted().noun
    if !@romaji.is_readable(symbols, at) {
      edges.push(
        english(at, end, surface, noun, unfinished_english_cost(end - at)),
      )
    } else if unfinished &&
      end - at >= UNFINISHED_LETTERS &&
      dictionary.lowest_cost(p) is Some(cost) &&
      cost < japanese {
      edges.push(
        english(at, end, surface, noun, cost + UNFINISHED_READABLE_COST),
      )
    }
  }
  let (formed, formed_read) = formed_words(dictionary, symbols, at, japanese)
  edges.append(formed)
  read = @cmp.maximum(read, formed_read)
  // パスと URL の区切りの隣の綴り (`/minomo/`) は、日本語として読まない。`.` の前は、日本語のこともある (`設定を.toml に`)
  if symbols[at].is_ascii_lowercase() {
    let after_slash = symbols.get(at - 1) == Some('/')
    edges.retain(edge => {
      !(edge.kind is Japanese &&
      (after_slash || symbols.get(edge.end) == Some('/')))
    })
  }
  (edges, read)
}

///|
/// `at` の `.` から `end` までの拡張子か TLD と、それより長い英単語 (`foo.component`)。後ろに続くローマ字が、拡張子の一部にならないように、ほかの語は無い。
fn suffix_edges(
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  at : Int32,
  end : Int32,
) -> (Array[Edge], Int32) {
  let (words, read) = listed_edges(dictionary, symbols, at + 1, names=false)
  // 英単語とみなすと、前の英単語と区切れなくなる
  let suffix = end => {
    ..literal(dictionary, symbols, at, end),
    kind: Japanese,
  }
  let edges = [suffix(end)]
  for word in words {
    if word.end > end {
      edges.push(suffix(word.end))
    }
  }
  (edges, read)
}

///|
/// `at` から始まる一覧の英単語と、そのために読んだ範囲の終わり。空白を含む見出しの語は、空白を越える。
fn listed_edges(
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  at : Int32,
  names~ : Bool,
) -> (Array[Edge], Int32) {
  let edges = []
  let mut read = at
  let mut prefix = dictionary.english()
  let mut has_space = false
  for end = at; prefix is Some(p); end = end + 1 {
    // 空白の前までを引き継ぐかどうかは `Search::run` が決めるので、空白の後ろでは `is_identifier` が読む範囲も含める
    read = @cmp.maximum(read, if has_space { end + 2 } else { end + 1 })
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
        !has_space &&
        symbols.get(end) is Some('s') &&
        !token.surface.iter().any(c => c.is_ascii_uppercase()) {
        read = @cmp.maximum(read, end + 1 + @romaji.LOOKAHEAD)
        if plural_end(symbols, end) is Some(plural) {
          let surface = String::from_array(symbols[at:plural])
          let cost = token.cost + PLURAL_COST
          edges.push(english(at, plural, surface, token.left, cost))
        }
      }
    }
    prefix = if end < symbols.length() {
      has_space = has_space || symbols[end] == ' '
      dictionary.advance(p, symbols[end].to_ascii_lowercase())
    } else {
      None
    }
  }
  (edges, read)
}

///|
/// 一覧に無い複数形 (`fixups`) の、元の語のコストに足すコスト
const PLURAL_COST : Int32 = 1000

///|
/// 小文字だけの語は、大文字で打鍵された文字を大文字にする (`Open`)。大文字を含む語の表記は、打鍵によらず一覧のとおり。
/// `Quizlet` の `zl` のように、打鍵が記号に置き換わる語は、文字が対応しないので一覧のとおりにする。
/// 空白を含む打鍵の中の、大文字で打鍵された語は、打鍵のとおりにする (`CLAUDE code` → CLAUDE Code)。
fn as_typed(surface : String, typed : ArrayView[Char]) -> String {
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
/// 空白。前後の区間の連接コストは、それぞれを単独で変換したときと同じになる。
fn space(at : Int32) -> Edge {
  let part = @dictionary.boundary
  { ..english(at, at + 1, " ", part, 0), kind: Space, }
}

///|
/// 一覧に無い英単語とみなした、`at` から `end` までの打鍵
fn literal(
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  at : Int32,
  end : Int32,
) -> Edge {
  english(
    at,
    end,
    String::from_array(symbols[at:end]),
    dictionary.unlisted().noun,
    CAPITALIZED_COST + CAPITALIZED_LETTER_COST * (end - at),
  )
}
