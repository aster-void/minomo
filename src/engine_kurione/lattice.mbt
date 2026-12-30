///|
/// 文頭から途中までの変換
priv struct Path {
  cost : Int32
  /// 最後の語の右品詞
  right : @dictionary.PartOfSpeech
  text : String
  words : Words
}

///|
/// 語の列。多くの変換で前半を共有するので、後ろからたどる。
priv enum Words {
  Start
  Word(Edge, previous~ : Words)
}

///|
fn Words::to_array(self : Words) -> Array[Edge] {
  let words = []
  for rest = self; rest is Word(edge, previous~); rest = previous {
    words.push(edge)
  }
  words.rev_in_place()
  words
}

///|
fn Path::reading(self : Path) -> String {
  self.words.to_array().map(word => word.reading).join("")
}

///|
/// `Edge` の `ends` を、文頭から並べる。
fn Path::ends(self : Path) -> Array[Int32] {
  self.words.to_array().iter().flat_map(word => word.ends.iter()).to_array()
}

///|
fn Words::contains(self : Words, reading : String, surface : String) -> Bool {
  for rest = self; rest is Word(edge, previous~); rest = previous {
    if edge.token.surface == surface && edge.reading == reading {
      return true
    }
  }
  false
}

///|
/// `at` から `end` までの打鍵が、`at` より前にもあるか
fn is_typed_before(symbols : ArrayView[Char], at : Int32, end : Int32) -> Bool {
  let length = end - at
  for start in 0..<=(at - length) {
    if symbols[start:start + length] == symbols[at:end] {
      return true
    }
  }
  false
}

///|
fn is_kanji(c : Char) -> Bool {
  c is ('々' | '\u{3400}'..<='\u{4DBF}' | '\u{4E00}'..<='\u{9FFF}')
}

///|
priv enum Kind {
  Japanese
  English
  /// 末尾の、打ちかけのローマ字
  Pending
  /// 打ち間違いを 1 か所直した、日本語の語
  Corrected
  /// 打ち間違いを 1 か所直した英単語
  CorrectedEnglish
  /// ほかに解釈が無い、小文字 1 文字
  Letter
  /// 打鍵の空白
  Space
}

///|
/// 記号列の途中から `end` までの語
priv struct Edge {
  end : Int32
  token : @dictionary.Token
  /// 日本語の語はかな、英単語は `token.surface` と同じ表記
  reading : String
  kind : Kind
  /// 語の中を、かな 1 つか英字 1 文字に区切る位置。最後は `end`
  ends : Array[Int32]
}

///|
/// 各位置に残す、右品詞の種類の数。1 位だけを求めるなら 4〜8 で足りるが、zenz に渡す候補に正解を残すには足りない。
const BEAM : Int32 = 16

///|
/// 漢字を含む語が、前にある語と読みも表記も同じときに、1 語ごとに下げるコスト。`この文を、あの分を` より `この文を、あの文を` を優先する。
/// 同音異義語を並べた文 (`紙の本と髪の上`) もあるので、僅差のときだけ順位が変わる大きさにする。
const REPEATED_COST : Int32 = 800

///|
/// 左文脈と表記が同じ、固有名詞 (`齋藤`) とかなの語 (`たしかに`) の、下げるコスト
const SAME_AS_LEFT_COST : Int32 = 800

///|
/// 左文脈と表記を揃える、かなの語の最小の長さ。`あと`・`とき` のような短い語は、書く人の好みでなく文法で表記が変わる。
const SAME_AS_LEFT_KANA : Int32 = 3

///|
/// 右品詞ごとに残す変換の数。文末が `。` の文は最後の右品詞が 1 種類なので、`CANDIDATES` より少ないと、候補の数もこの数までに減る。
const PATHS_PER_PART : Int32 = CANDIDATES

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
/// `splits_english` の語のつなぎ方のコスト。ほかの解釈が無いことがあるので、禁止はしない。
const SPLIT_ENGLISH_COST : Int32 = 20000

///|
/// `is_unfinished_kana` の略語のコスト。打ちかけのローマ字の解釈と同じ高さになる。
const UNFINISHED_KANA_COST : Int32 = 16000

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
/// 数字の前の綴り (`utf8`) を一覧に無い英単語とみなすのは、かなとして続けて読める部分がこの長さより短いとき。前の日本語まで 1 語にしない。
const DIGIT_KANA : Int32 = 4

///|
/// `at` から `end` までが、変数名 (`ime_bench`)・パス・URL の一部か。`.` と `/` は、文の区切りならプラグインが `。` と `・` にしている。
fn is_identifier(symbols : ArrayView[Char], at : Int32, end : Int32) -> Bool {
  let is_word = i => {
    symbols.get(i) is Some('a'..<='z' | 'A'..<='Z' | '0'..<='9')
  }
  let continues = match symbols.get(end) {
    Some('_') => is_word(end + 1)
    Some(':') => symbols.get(end + 1) is Some('/')
    Some('.' | '/') => true
    _ => false
  }
  continues ||
  (match symbols.get(at - 1) {
    Some('_') => is_word(at - 2)
    Some('.' | '/') => true
    _ => false
  })
}

///|
/// 単語の区切りを大文字で示す綴り (`camelCase`) か。日本語に続く略語 (`konoAPI`) は含まない。
fn is_camel_case(symbols : ArrayView[Char]) -> Bool {
  for i in 2..<symbols.length() {
    if symbols[i - 2].is_ascii_lowercase() &&
      symbols[i - 1].is_ascii_uppercase() &&
      symbols[i].is_ascii_lowercase() {
      return true
    }
  }
  false
}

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
        !splits_kana(symbols, at)
      ) ||
      is_identifier(symbols, at, end) ||
      is_camel_case(symbols[at:end]) {
      let edge = literal(dictionary, symbols, at, end)
      let cost = edge.token.cost +
        LONG_KANA_COST * @cmp.maximum(longest_kana - NAME_KANA, 0)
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
  let unfinished = unfinished && chunk.end == whole.length()
  let edges = unlisted(dictionary, symbols, at)
  let (spellings, spellings_read) = spellings(dictionary, symbols, at)
  edges.append(spellings)
  let mut read = spellings_read
  // 末尾まで打った打鍵で始まる日本語の語の、最小のコスト
  let mut japanese = @int.MAX_VALUE
  // 最後は、綴りのコスト
  let stack = [(at, dictionary.japanese(), "", [], 0)]
  while stack.pop() is Some((position, prefix, reading, ends, spelling)) {
    read = @cmp.maximum(read, position + @romaji.LOOKAHEAD)
    for token in dictionary.tokens(prefix) {
      let token = { ..token, cost: token.cost + spelling, }
      edges.push({ end: position, token, reading, kind: Japanese, ends, })
    }
    if position > at &&
      (position == symbols.length() || @romaji.is_pending(symbols, position)) &&
      dictionary.lowest_cost(prefix) is Some(cost) {
      japanese = @cmp.minimum(japanese, cost + spelling)
    }
    if position < symbols.length() {
      for unit in @romaji.units(symbols, position) {
        if advance_all(dictionary, prefix, unit.kana) is Some(next) {
          let end = position + unit.length
          let spelling = spelling + spelling_cost(unit)
          stack.push((end, next, reading + unit.kana, [..ends, end], spelling))
        }
      }
      // 名前の中の区切り (`ミ＝ゴ`)。`a=b` を日本語として読めるとみなさないように、`units` には含めない
      if symbols[position] == '=' &&
        dictionary.advance(prefix, '=') is Some(next) {
        let end = position + 1
        stack.push((end, next, reading + "=", [..ends, end], spelling))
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
  if dictionary.english_prefix(symbols[at:]) is Some(p) {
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
  // パスと URL の区切りの隣の綴り (`/minomo/`) は、日本語として読まない。`.` の隣は、文の終わりのこともある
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
      let surface = if !names || is_identifier(symbols, at, end) {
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
fn advance_all(
  dictionary : @dictionary.Dictionary,
  prefix : @dictionary.Prefix,
  kana : String,
) -> @dictionary.Prefix? {
  let mut prefix = prefix
  for c in kana {
    guard dictionary.advance(prefix, c) is Some(next) else { return None }
    prefix = next
  }
  Some(prefix)
}

///|
/// コストの低い順に最大 `limit` 個を保つ `kept` に、`path` を加える。同じ文字列は、コストの低い方だけを残す。
fn insert(kept : Array[Path], path : Path, limit : Int32) -> Unit {
  let mut at = kept.length()
  while at > 0 && kept[at - 1].cost > path.cost {
    at -= 1
  }
  if at == limit {
    return
  }
  match kept.search_by(k => k.text == path.text) {
    Some(i) if i < at => return
    Some(i) => ignore(kept.remove(i))
    None => if kept.length() == limit { ignore(kept.pop()) }
  }
  kept.insert(at, path)
}

///|
/// `paths` の後ろに、左品詞が `left` の語をつなぐ連接コストを足し、低い順に最大 `limit` 個にする。
fn connect(
  dictionary : @dictionary.Dictionary,
  paths : Iter[Path],
  left : @dictionary.PartOfSpeech,
  limit : Int32,
) -> Array[Path] {
  let kept = []
  for path in paths {
    let cost = path.cost + dictionary.connection(path.right, left)
    insert(kept, { ..path, cost, }, limit)
  }
  kept
}

///|
/// 同じ位置に届いた変換。右品詞ごとに最大 `PATHS_PER_PART` 個を、コストの低い順に持つ。
priv struct Reached(Map[@dictionary.PartOfSpeech, Array[Path]])

///|
/// 長さ `length` の記号列の、すべての位置
fn Reached::all(length : Int32) -> Array[Reached] {
  Array::makei(length + 1, _ => Reached(Map([])))
}

///|
fn Reached::paths(self : Reached) -> Iter[Path] {
  self.0.values().flat_map(group => group.iter())
}

///|
/// 右品詞を、コストの低い順に最大 `BEAM` 種類に絞る。
fn Reached::prune(self : Reached) -> Array[Path] {
  // `limits` ですべて捨てると、空のグループが残る
  let groups = self.0.values().filter(group => !(group is [])).to_array()
  groups.sort_by((a, b) => a[0].cost.compare(b[0].cost))
  let kept = []
  for group in groups.iter().take(BEAM) {
    kept.append(group)
  }
  kept
}

///|
/// 記号列の 1 つの位置についての、探索の途中結果
priv struct Column {
  /// この位置までの変換
  paths : Array[Path]
  /// この位置から始まる語
  edges : Array[Edge]
  /// `edges` のために読んだ範囲の終わり
  read : Int32
}

///|
/// 記号列を変換の候補にする探索。打鍵ごとの記号列は前回と先頭の大部分が一致するので、変わらない位置の途中結果を引き継ぐ。
priv struct Search {
  dictionary : @dictionary.Dictionary
  /// 英単語を辞書の表記にするか
  names : Bool
  /// 前回の左文脈
  mut left : String
  /// 前回の記号列を、英語の文の続きとみなしたか
  mut in_english : Bool
  /// 記号列を、打っている途中とみなすか。結果が変わるのは、記号列の末尾まで読む語だけ
  mut unfinished : Bool
  /// 前回の記号列
  mut symbols : Array[Char]
  mut chunks : Array[Chunk]
  /// 前回の記号列の、位置ごとの途中結果
  columns : Array[Column]
  /// 前回の記号列の末尾まで届いた変換の、最小のコスト。文末との連接コストは含まない
  mut lowest : Int32
  /// 前回の `correct` の、直した打ち間違いの数ごと・位置ごとの途中結果。`edges` は、打ち間違いを直した語
  corrected : Array[Array[Column]]
  /// 前回の `correct` の `limits` と、区間ごとの `Chunk::typos_ends`
  mut limits : Array[Int32]
  mut typos_ends : Array[(Int32, Int32)]
}

///|
fn Search::new(
  dictionary : @dictionary.Dictionary,
  names~ : Bool = true,
) -> Search {
  {
    dictionary,
    names,
    left: "",
    in_english: false,
    unfinished: true,
    symbols: [],
    chunks: [],
    columns: [],
    lowest: 0,
    corrected: [],
    limits: [],
    typos_ends: [],
  }
}

///|
/// 記号列全体の変換を、コストの低い順に最大 `limit` 個返す。`in_english` は、記号列を英語の文の続きとみなすか。`symbols` が空でなければ、必ず 1 個以上ある。
fn Search::run(
  self : Search,
  symbols : Array[Char],
  limit : Int32,
  left~ : String = "",
  unfinished~ : Bool = true,
  in_english~ : Bool = false,
) -> Array[Path] {
  if left != self.left || in_english != self.in_english {
    self.columns.clear()
    self.chunks = []
  }
  let mut same = 0
  while symbols.get(same) is Some(c) && self.symbols.get(same) == Some(c) {
    same += 1
  }
  let chunks = chunks(
    self.dictionary,
    symbols,
    self.chunks,
    same,
    unfinished~,
    in_english~,
  )
  let mut start = unchanged(self.columns, same)
  if chunks
    .iter()
    .zip(self.chunks.iter())
    .find_first(pair => !pair.0.is_same(pair.1))
    is Some((chunk, _)) {
    start = @cmp.minimum(start, chunk.start)
  }
  // `is_identifier` は前後の記号を、`is_camel_case` は後ろの大文字を見るので、記号が変わった区間では、`read` では引き継げる位置が決まらない
  let mut changed = same
  while changed > 0 && symbols[changed - 1] != ' ' {
    changed -= 1
  }
  let depends_on_context = (symbols : Array[Char]) => {
    let symbols = symbols[changed:chunk_end(symbols, changed)]
    symbols.any(c => c is ('_' | ':' | '.' | '/')) || is_camel_case(symbols)
  }
  if depends_on_context(symbols) || depends_on_context(self.symbols) {
    start = @cmp.minimum(start, changed)
  }
  self.columns.truncate(start)
  for columns in self.corrected {
    columns.truncate(@cmp.minimum(start, unchanged(columns, same)))
  }
  self.left = left
  self.in_english = in_english
  self.unfinished = unfinished
  self.symbols = symbols.copy()
  self.chunks = chunks
  // `start` より前は、引き継いだ途中結果に含まれるので空のまま
  let reached = Reached::all(symbols.length())
  let limits = Array::makei(symbols.length() + 1, at => {
    if at < start {
      @int.MIN_VALUE
    } else {
      @int.MAX_VALUE
    }
  })
  if start == 0 {
    reached[0].0[@dictionary.boundary] = [
      { cost: 0, right: @dictionary.boundary, text: "", words: Start, },
    ]
  }
  let mut chunk = 0
  for at in 0..<symbols.length() {
    if at > chunks[chunk].end {
      chunk += 1
    }
    if at >= start {
      let paths = reached[at].prune()
      let (edges, read) = if paths is [] {
        ([], at)
      } else if symbols[at] == ' ' {
        ([space(at)], at + 1)
      } else {
        let (edges, read) = edges(
          self.dictionary,
          symbols,
          at,
          chunks[chunk],
          unfinished~,
          names=self.names,
        )
        (edges.map(edge => self.prefer_left(edge)), read)
      }
      self.columns.push({ paths, edges, read, })
    }
    let { paths, edges, .. } = self.columns[at]
    self.join(at, paths, edges, limits, reached)
  }
  let paths = reached[symbols.length()].paths().to_array()
  self.lowest = lowest_cost(paths)
  connect(self.dictionary, paths.iter(), @dictionary.boundary, limit)
}

///|
/// 空白。前後の区間の連接コストは、それぞれを単独で変換したときと同じになる。
fn space(at : Int32) -> Edge {
  let part = @dictionary.boundary
  { ..english(at, at + 1, " ", part, 0), kind: Space, }
}

///|
/// 先頭の `same` 文字だけが前回と同じときに、途中結果を引き継げる位置の数
fn unchanged(columns : Array[Column], same : Int32) -> Int32 {
  columns.search_by(column => column.read > same).unwrap_or(columns.length())
}

///|
/// 左文脈と同じ表記を優先する。
///
/// 対象は、文脈から表記が決まらない固有名詞と、かなで書くかどうかが書く人の好みになる語だけ。
/// 漢字の普通の語は、同音異義語 (`橋` と `箸`) を取り違えるので優先しない。
fn Search::prefer_left(self : Search, edge : Edge) -> Edge {
  let surface = edge.token.surface
  let is_same = edge.kind is Japanese &&
    (if self.dictionary.is_proper_noun(edge.token) {
      contains_name(self.left, surface)
    } else {
      surface.length() >= SAME_AS_LEFT_KANA &&
      surface.iter().all(c => c is ('ぁ'..<='ゖ' | 'ァ'..<='ヺ' | 'ー')) &&
      self.left.contains(surface)
    })
  guard is_same else { return edge }
  {
    ..edge,
    token: { ..edge.token, cost: edge.token.cost - SAME_AS_LEFT_COST, },
  }
}

///|
/// `text` に `name` があるか。1 文字の名前 (`原`) は、ほかの語 (`大原`・`原因`) の一部を除く。
fn contains_name(text : String, name : String) -> Bool {
  if name.length() > 1 {
    return text.contains(name)
  }
  let mut rest = text[:]
  while rest.split_once(name) is Some((before, after)) {
    if !before.iter().last().map_or(false, is_kanji) &&
      !after.get_char(0).map_or(false, is_kanji) {
      return true
    }
    rest = after
  }
  false
}

///|
/// 位置 `at` までの変換 `paths` に、そこから始まる語 `edges` をつなぎ、届いた位置の `reached` に足す。
/// 届いた位置の `limits` 以上のコストになる変換は捨てる。
///
/// 英字の隣の語の打ち間違いは、日本語の語も英単語も直さない。直すと、一覧に無い英単語の続きが消える (`GitHub の actions` の `s`)。
fn Search::join(
  self : Search,
  at : Int32,
  paths : Array[Path],
  edges : Array[Edge],
  limits : Array[Int32],
  reached : Array[Reached],
) -> Unit {
  let lowest = lowest_cost(paths)
  // 左品詞ごとの、連接コストを足した変換
  let joined : Map[@dictionary.PartOfSpeech, Array[Path]] = Map([])
  for edge in edges {
    let { left, right, cost, surface, } = edge.token
    let limit = limits[edge.end]
    if paths is [] || lowest + cost >= limit {
      continue
    }
    let before = if edge.kind is (English | Letter) {
      let paths = paths
        .iter()
        .map(path => {
          guard path.words is Word(previous, ..) else { path }
          let cost = if splits_english(self.symbols, at, previous, edge) {
            SPLIT_ENGLISH_COST
          } else if self.unfinished &&
            is_unfinished_kana(self.symbols, at, previous, edge) {
            UNFINISHED_KANA_COST
          } else {
            0
          }
          { ..path, cost: path.cost + cost, }
        })
      connect(self.dictionary, paths, left, PATHS_PER_PART)
    } else {
      joined.get_or_init(left, () => {
        connect(self.dictionary, paths.iter(), left, PATHS_PER_PART)
      })
    }
    let group = reached[edge.end].0.get_or_init(right, () => [])
    // 変換ごとに語を探すと遅いので、同じ打鍵が前に無い語を先に除く
    let may_repeat = surface.iter().any(is_kanji) &&
      is_typed_before(self.symbols, at, edge.end)
    for path in before {
      let is_repeated = may_repeat && path.words.contains(edge.reading, surface)
      let cost = path.cost +
        cost -
        (if is_repeated { REPEATED_COST } else { 0 })
      if !may_repeat &&
        group.length() == PATHS_PER_PART &&
        cost >= group[PATHS_PER_PART - 1].cost {
        break
      }
      let is_beside_english = (
          edge.kind is (Corrected | CorrectedEnglish) &&
          is_letter(path.text.get_char(path.text.length() - 1))
        ) ||
        (
          path.words is Word({ kind: Corrected | CorrectedEnglish, .. }, ..) &&
          is_letter(surface.get_char(0))
        )
      if cost >= limit || is_beside_english {
        continue
      }
      insert(
        group,
        {
          cost,
          right,
          text: path.text + surface,
          words: Word(edge, previous=path.words),
        },
        PATHS_PER_PART,
      )
    }
  }
}

///|
/// `previous` の後ろに、`at` から始まる `edge` をつなぐと、一覧に無い英単語の一部を一覧の英単語とみなすことになる (`dot` → dOT・`camel` → CAMEl) か。
/// 複数形の `s` (`APIs`) と、大文字で区切った語 (`mRNA`) は除く。
fn splits_english(
  symbols : ArrayView[Char],
  at : Int32,
  previous : Edge,
  edge : Edge,
) -> Bool {
  match (previous.kind, edge.kind) {
    (Letter, English) => !symbols[at].is_ascii_uppercase()
    (English, Letter) => symbols[at] != 's'
    (English, English) =>
      (previous.token.surface.length() <= 2 || edge.token.surface.length() <= 2) &&
      !symbols[at:edge.end].iter().all(c => c.is_ascii_uppercase())
    _ => false
  }
}

///|
/// 日本語に続く、区間の末尾の略語 `edge` が、打ちかけのローマ字とも読めるか (`友だch`・`これはts`)
fn is_unfinished_kana(
  symbols : ArrayView[Char],
  at : Int32,
  previous : Edge,
  edge : Edge,
) -> Bool {
  previous.kind is Japanese &&
  edge.kind is English &&
  symbols.get(edge.end) is (None | Some(' ')) &&
  @romaji.is_pending(symbols[:edge.end], at)
}

///|
fn is_letter(c : Char?) -> Bool {
  c is Some('a'..<='z' | 'A'..<='Z')
}

///|
/// ある変換の、続く語の 1 か所だけを替えた変換
priv struct Variant {
  path : Path
  /// `path` と元の変換の、替えた所の `FOLLOWING` 語後までの部分。続きは同じなので、この 2 つの差だけを比べる
  part : Path
  original : Path
}

///|
/// `path` の中の、続く `SPAN` 語までの 1 か所だけを替えた変換を、コストと打ち間違いの減点の小さい順に最大 `limit` 個返す。`known` にあるものは除く。
/// `path` は、直前の `run` か `correct` の結果。
///
/// `run` の候補は、長い文では、安く替えられる語だけを替えたものばかりになる。
fn Search::variants(
  self : Search,
  path : Path,
  known : Array[Path],
  limit : Int32,
) -> Array[Variant] {
  let { dictionary, symbols, columns, .. } = self
  let words = path.words.to_array()
  // 1 語だけの文では、`run` の候補が足りている
  if words.length() == 1 {
    return []
  }
  // 語の前までの変換。最後は文全体
  let before = [
    Path::{ cost: 0, right: @dictionary.boundary, text: "", words: Start, },
  ]
  for word in words {
    before.push(before[before.length() - 1].append_word(dictionary, word))
  }
  let append = (path : Path, words : ArrayView[Edge]) => {
    words
    .iter()
    .fold(init=path, (path, word) => path.append_word(dictionary, word))
  }
  let costs = before.map(path => path.unscored_cost(dictionary))
  // 元の変換とのコストの差・替えた所の次の語までの部分・その部分の語の数
  let found = []
  for from in 0..<words.length() {
    for to in (from + 1)..<=@cmp.minimum(from + SPELLING_SPAN, words.length()) {
      let start = if from == 0 { 0 } else { words[from - 1].end }
      let end = words[to - 1].end
      let replaced = []
      if is_spelling(symbols, start, end) {
        let edge = literal(dictionary, symbols, start, end)
        replaced.push(before[from].append_word(dictionary, edge))
      }
      if to - from <= SPAN {
        let limits = Array::makei(symbols.length() + 1, at => {
          if at <= end {
            @int.MAX_VALUE
          } else {
            @int.MIN_VALUE
          }
        })
        let reached = Reached::all(end)
        reached[start].0[before[from].right] = [before[from]]
        for at in start..<end {
          let edges = [
            ..columns[at].edges,
            ..literals(dictionary, symbols, at, end),
          ]
          self.join(at, reached[at].prune(), edges, limits, reached)
        }
        replaced.append(reached[end].paths().to_array())
        for edge in respelled(symbols, start, words[from:to]) {
          replaced.push(before[from].append_word(dictionary, edge))
        }
      }
      let following = @cmp.minimum(to + FOLLOWING, words.length())
      for replaced in replaced {
        let part = append(replaced, words[to:following])
        let cost = part.unscored_cost(dictionary) - costs[following]
        found.push((cost, part, following))
      }
    }
  }
  found.sort_by_key(entry => entry.0)
  let seen = Set::from_iter([path, ..known].iter().map(path => path.text))
  found
  .iter()
  .map(entry => {
    let (_, part, following) = entry
    let path = append(part, words[following:])
    Variant::{ path, part, original: before[following], }
  })
  .filter(variant => seen.insert_and_check(variant.path.text))
  .take(limit)
  .to_array()
}

///|
/// 文末とみなしたコストと、打ち間違いの減点の和。採点しない変換どうしを比べる。
fn Path::unscored_cost(
  self : Path,
  dictionary : @dictionary.Dictionary,
) -> Int32 {
  let mut cost = self.cost +
    dictionary.connection(self.right, @dictionary.boundary)
  for rest = self.words; rest is Word(word, previous~); rest = previous {
    if word.kind is (Corrected | CorrectedEnglish) {
      cost += corrected_cost
    }
  }
  cost
}

///|
/// `at` から始まり `end` までに終わる、一覧に無い英単語とみなせる綴り (`httpd`・`css2xyz`・`gtk-x`) すべて。
/// ローマ字として読めず、前後のかなの綴りを途中で区切らないものだけなので、打ち間違いの無いローマ字にはほとんど無い。
/// `run` では使わない。使うと、打ち間違いを直さずに英単語にする。
fn literals(
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  at : Int32,
  end : Int32,
) -> Array[Edge] {
  guard is_letter(symbols.get(at)) && !splits_kana(symbols, at) else {
    return []
  }
  let edges = []
  for i in at..<end {
    let c = symbols[i]
    let is_word = c.is_ascii_alphabetic() || c.is_ascii_digit()
    guard is_word || c is '-' else { break }
    if is_word &&
      !splits_kana(symbols, i + 1) &&
      !@romaji.is_kana(symbols[at:i + 1]) {
      edges.push(literal(dictionary, symbols, at, i + 1))
    }
  }
  edges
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

///|
/// 位置 `at` が、かな 1 つの綴りの途中 (`k|a`) か、促音の子音の間 (`k|ka`) か。母音の前の `xn` (`xni`) は、ん でなく、x と、`n` で始まるかなとみなす。
fn splits_kana(symbols : ArrayView[Char], at : Int32) -> Bool {
  guard symbols.get(at - 1) is Some(before) && symbols.get(at) is Some(after) else {
    return false
  }
  if before == after && is_consonant(before) {
    return true
  }
  for start in @cmp.maximum(at - @romaji.LOOKAHEAD + 1, 0)..<at {
    let is_x = symbols[start:at + 1] == ['x', 'n'] &&
      symbols.get(at + 1) is Some('a' | 'i' | 'u' | 'e' | 'o')
    if !is_x &&
      @romaji.units(symbols, start).any(unit => start + unit.length > at) {
      return true
    }
  }
  false
}

///|
/// 語尾のあるカタカナの動詞 (`バズる`) のコストを、語をカタカナにするコストより下げる量
const STEM_BONUS : Int32 = 4000

///|
/// カタカナの語幹に付く、ら行五段活用の語尾 (`バズる`・`ググりたい`) の先頭
let verb_endings : ReadOnlyArray[String] = [
  "る", "った", "って", "っち", "らな", "らせ", "られ", "りた", "りま",
  "りそ", "りつ", "りす", "れば", "れる", "れた", "れな", "ろう",
]

///|
/// `at` から始まる `words` を 1 語とみなして、かな・カタカナ・語幹だけをカタカナにしたもの
fn respelled(
  symbols : ArrayView[Char],
  at : Int32,
  words : ArrayView[Edge],
) -> Array[Edge] {
  let edges = []
  let last = words[words.length() - 1]
  if words.iter().all(word => word.kind is (Japanese | Corrected)) {
    let typed = symbols[at:last.end]
    // 打ち間違いを直した語は、打鍵のとおりのかな (`すっごい`) にする
    let kana = if words.iter().any(word => word.kind is Corrected) &&
      @romaji.is_kana(typed) {
      @romaji.to_kana(typed)
    } else {
      words.iter().map(word => word.reading).join("")
    }
    let cost = words
      .iter()
      .fold(init=RESPELLED_COST, (cost, word) => cost + word.token.cost)
    let push = (surface, cost) => {
      edges.push({
        ..last,
        token: {
          left: words[0].token.left,
          right: last.token.right,
          cost,
          surface,
        },
      })
    }
    push(kana, cost)
    push(@romaji.to_katakana(kana), cost)
    let chars = kana.to_array()
    for i in 2..<chars.length() {
      let ending = String::from_array(chars[i:])
      if ending == "り" ||
        verb_endings.iter().any(head => ending.has_prefix(head)) {
        let stem = @romaji.to_katakana(String::from_array(chars[:i]))
        push(stem + ending, cost - STEM_BONUS)
      }
    }
  }
  edges
}

///|
/// `at` から `end` までが、英単語とみなせる綴りか。`gtk-x`・`css2xyz` のような、`-` と数字を含む綴りも含む。
fn is_spelling(symbols : ArrayView[Char], at : Int32, end : Int32) -> Bool {
  is_letter(symbols.get(at)) &&
  symbols[end - 1] != '-' &&
  symbols[at:end]
  .iter()
  .all(c => c.is_ascii_alphabetic() || c.is_ascii_digit() || c is '-')
}

///|
/// `variants` で、まとめて替える語の最大の数
const SPAN : Int32 = 2

///|
/// `variants` で、まとめて打鍵のままの英単語にする語の最大の数
const SPELLING_SPAN : Int32 = 3

///|
/// `variants` の、替えた所の後ろで比べる語の数
const FOLLOWING : Int32 = 1

///|
/// `variants` の順序を決めるときに、打ち間違い 1 か所に足すコスト。採点しない候補でも、打鍵のとおりの変換を先に並べる。
let corrected_cost : Int32 = (TYPO_PENALTY / COST_WEIGHT).to_int()

///|
/// 語をかなとカタカナにするコスト。語のコストに足す。下げると、かなだけを替えた候補が一覧の前に並ぶ。
const RESPELLED_COST : Int32 = 6000

///|
/// 同じ読みの、2 つの変換の違う所
#derive(Eq, Debug)
priv struct Difference {
  /// 違う所の前までの、zenz に渡す文
  before : String
  reading : String
  texts : (String, String)
}

///|
/// 違う所に、日本語でない語か、読みの違う語があれば None。`spoken` は、zenz に渡す語の表記
fn Difference::between(
  a : ArrayView[Edge],
  b : ArrayView[Edge],
  spoken : (Edge) -> String,
) -> Difference? {
  let is_same = (a : Edge, b : Edge) => {
    a.end == b.end && a.token.surface == b.token.surface
  }
  let mut before = ""
  let mut rest = (a, b)
  while rest is ([a, .. rest_a], [b, .. rest_b]) && is_same(a, b) {
    before = "\{before}\{spoken(a)}"
    rest = (rest_a, rest_b)
  }
  while rest is ([.. rest_a, a], [.. rest_b, b]) && is_same(a, b) {
    rest = (rest_a, rest_b)
  }
  let (a, b) = rest
  let reading = (words : ArrayView[Edge]) => {
    words.iter().map(word => word.reading).join("")
  }
  let text = (words : ArrayView[Edge]) => {
    words.iter().map(word => word.token.surface).join("")
  }
  guard [..a, ..b].iter().all(word => word.kind is Japanese) &&
    reading(a) == reading(b) &&
    text(a) != text(b) else {
    return None
  }
  Some({ before, reading: reading(a), texts: (text(a), text(b)), })
}

///|
fn Path::append_word(
  self : Path,
  dictionary : @dictionary.Dictionary,
  word : Edge,
) -> Path {
  let { left, right, cost, surface, } = word.token
  {
    cost: self.cost + dictionary.connection(self.right, left) + cost,
    right,
    text: self.text + surface,
    words: Word(word, previous=self.words),
  }
}
