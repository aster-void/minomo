///|
/// 日本語の語
pub(all) struct Word {
  reading : String
  token : Token
}

///|
/// 辞書の材料
pub(all) struct Sources {
  words : Array[Word]
  connections : Connections
  /// Mozc の id.def の品詞の名前と番号
  parts : Map[String, PartOfSpeech]
  /// 一覧で選んだ英単語
  english : Array[String]
  /// 一覧に無い英単語。大文字と小文字だけが違う語 (`target` と `Target`) は、先にあるほうを使う
  common_english : Array[String]
  /// 一覧にも `common_english` にも無い製品名・パッケージ名と、くだけた表記 (`dont`)。打ち間違いを直した先にはしない
  names : Array[String]
  /// 固有名詞でない英単語すべて。小文字だけの綴り。ほかの一覧に同じ表記が無い語は、日本語の打鍵には混ぜず、空白で区切った打鍵だけに使う
  lowercase_english : Array[String]
  /// 空白を含む名前。`english` と重複してもよい
  phrases : Array[String]
  /// 小文字だけの英単語と、対応するカタカナの語
  loanwords : Array[(String, Array[String])]
  /// 除く語 (読み・表記)
  excluded : Array[(String, String)]
  /// 方言の品詞と、同じ働きの標準語の品詞
  dialect_parts : Array[(PartOfSpeech, PartOfSpeech)]
  /// 前の語の読み・表記・次の語の表記の先頭・引くコスト
  collocations : Array[(String, String, String, Int32)]
}

///|
/// 名前が `prefix` で始まる品詞すべて
fn Sources::parts_of(self : Sources, prefix : String) -> Set[PartOfSpeech] {
  let parts = Set([])
  for name, part in self.parts {
    if name.has_prefix(prefix) {
      parts.insert(part)
    }
  }
  parts
}

///|
/// 連接表。`costs` は `size` 行 `size` 列で、行が左の語の右品詞。
pub(all) struct Connections {
  size : Int32
  costs : Array[Int32]
}

///|
/// `Sources` の `english` と `phrases` の語の生起コスト。Mozc の単位 (-500 log 確率) で、頻度によらず一律。
///
/// Stack Overflow の頻度から決めた値より正解が多かった。高くすると英単語がローマ字の読みに負け、
/// 3000 まで下げると英単語が日本語の文に割り込む。
pub const ENGLISH_COST : Int32 = 4000

///|
/// `common_english` と `names` の語の生起コスト。大文字で始まる綴り (`CAPITALIZED_COST`) と同じく、長さに比例させる。
const COMMON_ENGLISH_COST : Int32 = 4000

///|
const COMMON_ENGLISH_LETTER_COST : Int32 = 900

///|
/// 日本語の語の見出しに使える文字。ほかの文字を含む見出しは、打鍵から作れない。
fn is_reading(key : String) -> Bool {
  key
  .iter()
  .all(c => c is ('ぁ'..<='ゖ' | 'ー' | '、' | '。' | '・' | '='))
}

///|
/// `items` の中の `item` の番号。無ければ後ろに加える。
fn[T : Eq] index_of(items : Array[T], item : T) -> Int32 {
  items
  .search(item)
  .unwrap_or_else(() => {
    items.push(item)
    items.length() - 1
  })
}

///|
/// 語のコストは 0 以上でしか書き出せないので、負のコストの語には、連接コストをその分だけ下げた左品詞を割り当てる。連接コストは 0 より下がらない。
fn with_preferred(sources : Sources) -> Sources {
  let { size, costs, } = sources.connections
  // 元の左品詞と、下げる量
  let preferred : Array[(Int32, Int32)] = []
  let words = sources.words.map(word => {
    guard word.token.cost < 0 else { return word }
    let key = (word.token.left.0, -word.token.cost)
    let at = index_of(preferred, key)
    {
      ..word,
      token: { ..word.token, left: PartOfSpeech(size + at), cost: 0, },
    }
  })
  let extended = []
  let new_size = size + preferred.length()
  for right in 0..<new_size {
    // 増やした品詞は左品詞にだけ使うので、右品詞としての行は参照されない
    let row = if right < size { right } else { 0 }
    for left in 0..<size {
      extended.push(costs[row * size + left])
    }
    for item in preferred {
      let (left, bonus) = item
      extended.push(@cmp.maximum(costs[row * size + left] - bonus, 0))
    }
  }
  { ..sources, words, connections: { size: new_size, costs: extended, }, }
}

///|
/// 数詞と助数詞以外の語から数詞への連接コストを下げる量。Mozc のコストでは、数詞の連接が普通の名詞より 1000〜2000 高く、`午後二時` が `午後虹` に負ける。
/// 1500 は、0・1000 より正解が多かった。
const NUMBER_BONUS : Int32 = 1500

///|
/// 数詞の中と助数詞の後ろでは下げない。下げると、数詞を細かく区切る変換 (`一日二百本`・`二点一球五キロ`) ほど優先される。
fn with_number_bonus(sources : Sources) -> Sources {
  let numbers = sources.parts_of("名詞,数,")
  let counters = sources.parts_of("名詞,接尾,助数詞,")
  let { size, costs, } = sources.connections
  let costs = costs.copy()
  for right in 0..<size {
    let part = PartOfSpeech(right)
    if numbers.contains(part) || counters.contains(part) {
      continue
    }
    for left in numbers {
      let at = right * size + left.0
      costs[at] = @cmp.maximum(costs[at] - NUMBER_BONUS, 0)
    }
  }
  { ..sources, connections: { size, costs, }, }
}

///|
/// 方言の品詞の前の連接コストが、標準語の品詞を上回ってよい量。0 にすると、同じ読みの標準語 (`本屋` と `本や`) に優先する。
const DIALECT_MARGIN : Int32 = 1000

///|
/// 方言の品詞の連接コストの上限を、同じ働きの標準語の品詞から決める。
fn with_dialect_parts(sources : Sources) -> Sources {
  let { size, costs, } = sources.connections
  let costs = costs.copy()
  for pair in sources.dialect_parts {
    let (dialect, standard) = pair
    for right in 0..<size {
      let row = right * size
      costs[row + dialect.0] = @cmp.minimum(
        costs[row + dialect.0],
        costs[row + standard.0] + DIALECT_MARGIN,
      )
    }
  }
  // 方言の語が続く連接 (`へん`+`や`) も下がるように、前の連接をすべて下げてから行う
  for pair in sources.dialect_parts {
    let (dialect, standard) = pair
    for left in 0..<size {
      let at = dialect.0 * size + left
      costs[at] = @cmp.minimum(costs[at], costs[standard.0 * size + left])
    }
  }
  { ..sources, connections: { size, costs, }, }
}

///|
/// 表記がカタカナの語の、最小のコスト
fn katakana_costs(words : Array[Word]) -> Map[String, Int32] {
  let costs : Map[String, Int32] = Map([])
  for word in words {
    let { surface, cost, .. } = word.token
    if surface.iter().all(c => c is ('ァ'..<='ヺ' | 'ー')) &&
      costs.get(surface).map_or(true, known => cost < known) {
      costs[surface] = cost
    }
  }
  costs
}

///|
/// 最もよく使う表記。英単語と別の語 (`rocket` のルッコラ) や、珍しい表記 (`service` のサーヴィス) が混ざっている。
fn common_katakana(
  katakana : Array[String],
  costs : Map[String, Int32],
) -> String? {
  let mut common = None
  for word in katakana {
    let cost = costs.get_or_default(word, @int.MAX_VALUE)
    if common.map_or(true, known => (cost, word) < known) {
      common = Some((cost, word))
    }
  }
  common.map(known => known.1)
}

///|
/// 綴りが、日本語の打鍵の途中と一致しやすいか。短い語と、ローマ字として読める語 (`hats`)。
/// `l` の綴りは小書きのかなになるだけなので、`l` を含む語 (`latte`) は、読めても日本語の打鍵とは一致しにくい。
/// 子音で終わる長い語 (`idiomatic`) も、続きが母音でなければ読めないので、一致しにくい。5 文字の語 (`saber`) は、打ち間違いを含む日本語の打鍵 (`saberendesu`) と一致することがある。
pub fn is_like_romaji(word : String) -> Bool {
  let word = word.to_lower()
  let is_long = word.length() >= 6 &&
    !(word is [.., 'a' | 'i' | 'u' | 'e' | 'o' | 'n'])
  word.length() < 3 ||
  (!word.contains("l") && !is_long && @romaji.is_readable(word.to_array(), 0))
}

///|
/// 英単語の綴りが、カタカナの語のローマ字でもあるか (`pen`)
fn is_same_spelling(word : String, katakana : String) -> Bool {
  let word = word.to_array()
  @romaji.is_readable(word, 0) &&
  @romaji.to_katakana(@romaji.to_kana(word)) == katakana
}

///|
/// `preprocess` は、打鍵からエンジンに渡す記号列を作る関数。英単語の見出しを、エンジンが受け取る記号列に揃える (`Node.js` → `node。js`)。
pub fn build(sources : Sources, preprocess : (String) -> String) -> Bytes raise {
  guard sources.connections.costs.length() ==
    sources.connections.size * sources.connections.size else {
    fail("連接表の大きさが合わない")
  }
  let (sources, numerals) = with_counters(
    with_number_bonus(with_dialect_parts(sources)),
  )
  let sources = with_preferred(sources)
  fn id(name : String) -> Int32 raise {
    match sources.parts.get(name) {
      Some(id) => id.0
      None => fail("無い品詞: \{name}")
    }
  }
  let noun = id("名詞,一般,*,*,*,*,*")
  let proper_nouns = sources
    .parts_of("名詞,固有名詞,")
    .iter()
    .map(part => part.0)
    .to_array()
  proper_nouns.sort()
  guard proper_nouns is [first_proper_noun, ..] &&
    proper_nouns.last() is Some(last_proper_noun) &&
    last_proper_noun - first_proper_noun + 1 == proper_nouns.length() else {
    fail("固有名詞の品詞の番号が連続していない")
  }
  let excluded = Set::from_iter(sources.excluded.iter())
  let rows : Array[(String, Int32, Int32, Int32, String)] = []
  for word in sources.words {
    let { reading, token: { left, right, cost, surface, }, } = word
    if is_reading(reading) && !excluded.contains((reading, surface)) {
      rows.push((reading, left.0, right.0, cost, surface))
    }
  }
  let seen = Set([])
  for entry in numerals {
    let (word, numeral) = entry
    let { reading, token: { surface, .. }, } = word
    if is_reading(reading) && seen.insert_and_check((reading, surface)) {
      rows.push(("\{NUMERAL}\{reading}", noun, noun, numeral.code(), surface))
    }
  }
  let english_parts = [
    noun,
    id("名詞,固有名詞,一般,*,*,*,*"),
    id("名詞,サ変接続,*,*,*,*,*"),
  ]
  let english : Map[String, String] = Map([])
  let add_listed = (key : String, word : String) => {
    english[key] = word
    for part in english_parts {
      rows.push(("\{ENGLISH}\{key}", part, part, ENGLISH_COST, word))
    }
  }
  for word in sources.english {
    let key = preprocess(word.to_lower())
    if english.get(key) is Some(other) {
      fail("英単語の重複: \{other} と \{word}")
    }
    add_listed(key, word)
  }
  for word in sources.phrases {
    let key = preprocess(word.to_lower())
    if !english.contains(key) {
      add_listed(key, word)
    }
  }
  // アポストロフィを省いた綴り (`dennys` → Denny's) と、空白も省いた綴り (`claudecode` → Claude Code)
  for word in [..sources.english, ..sources.phrases] {
    let shortened = word.to_lower().replace_all(old="'", new="")
    let joined = shortened.replace_all(old=" ", new="")
    let keys = if is_like_romaji(joined) {
      [shortened]
    } else {
      [shortened, joined]
    }
    for key in keys.map(preprocess) {
      if !english.contains(key) {
        add_listed(key, word)
      }
    }
  }
  let add = (word : String, is_name : Bool) => {
    let key = preprocess(word.to_lower())
    if !english.contains(key) {
      english[key] = word
      let cost = COMMON_ENGLISH_COST +
        COMMON_ENGLISH_LETTER_COST * word.length()
      rows.push(("\{ENGLISH}\{key}", noun, noun, cost, word))
      if is_name {
        rows.push(("\{NAME}\{key}", noun, noun, 0, word))
      }
    }
  }
  for word in sources.common_english {
    add(word, false)
  }
  for word in sources.names {
    add(word, true)
  }
  for word in sources.lowercase_english {
    let key = preprocess(word)
    if english.get(key) != Some(word) {
      rows.push(("\{COMMON_ENGLISH}\{key}", noun, noun, 0, word))
    }
  }
  let used = Set::from_iter(english.values())
  let costs = katakana_costs(sources.words)
  for loanword in sources.loanwords {
    let (word, katakana) = loanword
    if used.contains(word) &&
      common_katakana(katakana, costs) is Some(katakana) &&
      !is_same_spelling(word, katakana) {
      rows.push(("\{LOANWORD}\{word}", noun, noun, 0, katakana))
    }
  }
  for collocation in sources.collocations {
    let (reading, surface, after, bonus) = collocation
    rows.push((
      "\{COLLOCATION}\{reading}\{COLLOCATION_SEPARATOR}\{surface}\{COLLOCATION_SEPARATOR}\{after}",
      boundary.0,
      boundary.0,
      bonus,
      "",
    ))
  }
  rows.sort_by((a, b) => {
    // `Dictionary::advance` が引く順序。`compare` は長さを先に比べる
    let order = a.0.lexical_compare(b.0)
    if order != 0 {
      order
    } else {
      (a.3, a.1, a.2, a.4).compare((b.3, b.1, b.2, b.4))
    }
  })
  let key_offsets = Buffer()
  let first_tokens = Buffer()
  let surface_offsets = Buffer()
  let tokens = Buffer()
  let key_text = Buffer()
  let surface_text = Buffer()
  let mut keys = 0
  for i, row in rows {
    let (key, left, right, cost, surface) = row
    if i == 0 || rows[i - 1].0 != key {
      key_offsets.write_int_le(key_text.length() / 2)
      first_tokens.write_int_le(i)
      key_text.write_string_utf16le(key)
      keys += 1
    }
    surface_offsets.write_int_le(surface_text.length() / 2)
    surface_text.write_string_utf16le(surface)
    write_u16(tokens, left)
    write_u16(tokens, right)
    write_u16(tokens, cost)
  }
  key_offsets.write_int_le(key_text.length() / 2)
  first_tokens.write_int_le(rows.length())
  surface_offsets.write_int_le(surface_text.length() / 2)
  let { size, costs, } = sources.connections
  let connections = Buffer()
  for cost in costs {
    write_u16(connections, cost)
  }
  let out = Buffer()
  for
    n in [
      MAGIC,
      keys,
      rows.length(),
      size,
      noun,
      id("名詞,数,アラビア数字,*,*,*,*"),
      id("記号,アルファベット,*,*,*,*,*"),
      id("記号,一般,*,*,*,*,*"),
      first_proper_noun,
      last_proper_noun,
    ] {
    out.write_int_le(n)
  }
  for
    section in [
      key_offsets, first_tokens, surface_offsets, tokens, connections, key_text,
      surface_text,
    ] {
    out.write_bytesview(section.to_bytes()[:])
  }
  out.to_bytes()
}

///|
fn write_u16(buffer : Buffer, n : Int32) -> Unit raise {
  guard n is (0..<=0xFFFF) else { fail("16 ビットに収まらない: \{n}") }
  buffer.write_uint16_le(n.to_uint16())
}
