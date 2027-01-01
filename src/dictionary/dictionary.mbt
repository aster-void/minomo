///|
/// 品詞。Mozc の id.def の番号で、連接表の行と列を指す。
#derive(Eq, Hash)
pub(all) struct PartOfSpeech(Int32)

///|
/// 文頭と文末
pub let boundary : PartOfSpeech = PartOfSpeech(0)

///|
/// `left` は左の語、`right` は右の語との連接に使う品詞。
pub(all) struct Token {
  left : PartOfSpeech
  right : PartOfSpeech
  cost : Int32
  surface : String
}

///|
/// 辞書に無い文字の品詞
pub(all) struct Unlisted {
  noun : PartOfSpeech
  number : PartOfSpeech
  letter : PartOfSpeech
  symbol : PartOfSpeech
}

///|
/// 辞書。`build` が作るファイルの中身をそのまま持ち、引くたびに読む。
///
/// ファイルは次の順に並ぶ (リトルエンディアン、文字列は UTF-16)。
/// - `magic`・見出しの数・語の数・品詞の数・`Unlisted` の 4 つ・固有名詞の品詞の最初と最後の番号 (各 u32)
/// - 見出しの文字列の開始位置と、見出しの最初の語の番号 (各 u32 が見出しの数 + 1 個)
/// - 語の表記の開始位置 (u32 が語の数 + 1 個)
/// - 語の左品詞・右品詞・コスト (各 u16)
/// - 連接表 (u16 が品詞の数の 2 乗個)
/// - 見出しの文字列 (コード単位の昇順)
/// - 語の表記
struct Dictionary {
  bytes : Bytes
  keys : Int32
  parts : Int32
  unlisted : Unlisted
  /// 固有名詞の品詞の、最初と最後の番号
  proper_nouns : (Int32, Int32)
  key_offsets : Int32
  first_tokens : Int32
  surface_offsets : Int32
  tokens : Int32
  connections : Int32
  key_text : Int32
  surface_text : Int32
}

///|
const MAGIC : Int32 = 0x324E484D

///|
const HEADER : Int32 = 40

///|
fn u16(bytes : Bytes, at : Int32) -> Int32 {
  bytes.unsafe_read_uint16_le(at).to_int()
}

///|
fn u32(bytes : Bytes, at : Int32) -> Int32 {
  bytes.unsafe_read_uint32_le(at).reinterpret_as_int()
}

///|
/// `build` の出力を読む。
pub fn Dictionary::parse(bytes : Bytes) -> Dictionary raise {
  guard bytes.length() >= HEADER && u32(bytes, 0) == MAGIC else {
    fail("辞書のファイルでない")
  }
  let keys = u32(bytes, 4)
  let count = u32(bytes, 8)
  let parts = u32(bytes, 12)
  let key_offsets = HEADER
  let first_tokens = key_offsets + (keys + 1) * 4
  let surface_offsets = first_tokens + (keys + 1) * 4
  let tokens = surface_offsets + (count + 1) * 4
  let connections = tokens + count * 6
  let key_text = connections + parts * parts * 2
  guard key_text <= bytes.length() else { fail("途中で切れている") }
  let surface_text = key_text + u32(bytes, first_tokens - 4) * 2
  guard surface_text + u32(bytes, tokens - 4) * 2 == bytes.length() else {
    fail("途中で切れている")
  }
  {
    bytes,
    keys,
    parts,
    unlisted: {
      noun: PartOfSpeech(u32(bytes, 16)),
      number: PartOfSpeech(u32(bytes, 20)),
      letter: PartOfSpeech(u32(bytes, 24)),
      symbol: PartOfSpeech(u32(bytes, 28)),
    },
    proper_nouns: (u32(bytes, 32), u32(bytes, 36)),
    key_offsets,
    first_tokens,
    surface_offsets,
    tokens,
    connections,
    key_text,
    surface_text,
  }
}

///|
pub fn Dictionary::unlisted(self : Dictionary) -> Unlisted {
  self.unlisted
}

///|
pub fn Dictionary::is_proper_noun(self : Dictionary, token : Token) -> Bool {
  let (first, last) = self.proper_nouns
  token.right.0 >= first && token.right.0 <= last
}

///|
/// 隣り合う 2 語の連接コスト
pub fn Dictionary::connection(
  self : Dictionary,
  left : PartOfSpeech,
  right : PartOfSpeech,
) -> Int32 {
  u16(self.bytes, self.connections + (left.0 * self.parts + right.0) * 2)
}

///|
/// 先頭の `depth` 文字が同じ見出しの範囲 `[start, end)`
struct Prefix {
  start : Int32
  end : Int32
  depth : Int32
}

///|
/// 日本語の語の見出し (ひらがな) を先頭から引く。
pub fn Dictionary::japanese(self : Dictionary) -> Prefix {
  { start: 0, end: self.keys, depth: 0, }
}

///|
/// 英単語の見出しの先頭に付け、日本語の語の見出しと区別する文字
const ENGLISH : Char = '\u{1}'

///|
/// 英単語の見出しを先頭から引く。
pub fn Dictionary::english(self : Dictionary) -> Prefix? {
  self.advance(self.japanese(), ENGLISH)
}

///|
/// `Sources` の `lowercase_english` のうち、`ENGLISH` の見出しに同じ表記が無い語の見出しの先頭に付ける文字
const COMMON_ENGLISH : Char = '\u{2}'

///|
/// 固有名詞でない英単語のうち、`english` に同じ表記が無い語の見出しを先頭から引く。
/// 日本語の打鍵に混ぜない語 (`hats`) と、固有名詞などと同じ綴りの語 (`notion`)
pub fn Dictionary::common_english(self : Dictionary) -> Prefix? {
  self.advance(self.japanese(), COMMON_ENGLISH)
}

///|
/// 数詞と助数詞の見出しの先頭に付ける文字。語のコストの代わりに `Numeral::code` を持つ
const NUMERAL : Char = '\u{3}'

///|
/// 漢数字を算用数字にできる語
pub(all) enum Numeral {
  /// 数詞 (`二十`)
  Number
  /// 助数詞 (`枚`)
  Counter
  /// 助数詞の付いた数詞 (`三階`)
  Counted
}

///|
fn Numeral::code(self : Numeral) -> Int32 {
  match self {
    Number => 0
    Counter => 1
    Counted => 2
  }
}

///|
/// 読みが `reading`、表記が `surface` の、数詞か助数詞の語
pub fn Dictionary::numeral(
  self : Dictionary,
  reading : String,
  surface : String,
) -> Numeral? {
  guard self
    .special(NUMERAL, reading)
    .iter()
    .find_first(t => t.surface == surface)
    is Some({ cost, .. }) else {
    return None
  }
  [Number, Counter, Counted].iter().find_first(n => n.code() == cost)
}

///|
/// 英単語か。大文字と小文字は区別しない。
pub fn Dictionary::is_english(self : Dictionary, word : String) -> Bool {
  let word = word.to_lower()
  [ENGLISH, COMMON_ENGLISH]
  .iter()
  .any(kind => !(self.special(kind, word) is []))
}

///|
/// `Sources` の `loanwords` の語の見出しの先頭に付ける文字
const LOANWORD : Char = '\u{4}'

///|
/// 小文字だけの英単語 `word` を、日本語の文章で書くときのカタカナの語。
/// 綴りがカタカナの語のローマ字でもある語 (`pen`) には無い。どちらの表記にするかを、`word` のままの確率で決めるため。
pub fn Dictionary::loanword(self : Dictionary, word : String) -> String? {
  guard self.special(LOANWORD, word) is [token, ..] else { return None }
  Some(token.surface)
}

///|
/// 共起する語の組の見出しの先頭に付ける文字
const COLLOCATION : Char = '\u{6}'

///|
/// 共起する語の組の、前の語と次の語の間の文字
const COLLOCATION_SEPARATOR : Char = '\u{1F}'

///|
/// `Sources` の `collocations` の組のうち、前の語の読みと表記が `reading`・`surface`、次の語の表記が `after` で始まるものの、引くコストの最大。
/// 組が無ければ 0。
pub fn Dictionary::collocation(
  self : Dictionary,
  reading : String,
  surface : String,
  after : String,
) -> Int32 {
  let mut prefix = match self.advance(self.japanese(), COLLOCATION) {
    Some(prefix) => prefix
    None => return 0
  }
  guard self.advance_all(prefix, reading.iter()) is Some(next) else {
    return 0
  }
  prefix = next
  guard self.advance(prefix, COLLOCATION_SEPARATOR) is Some(next) else {
    return 0
  }
  guard self.advance_all(next, surface.iter()) is Some(next) else {
    return 0
  }
  prefix = next
  guard self.advance(prefix, COLLOCATION_SEPARATOR) is Some(next) else {
    return 0
  }
  prefix = next
  let mut bonus = 0
  for c in after {
    guard self.advance(prefix, c) is Some(next) else { break }
    prefix = next
    for token in self.tokens(prefix) {
      bonus = @cmp.maximum(bonus, token.cost)
    }
  }
  bonus
}

///|
/// `Sources` の `names` の語の見出しの先頭に付ける文字
const NAME : Char = '\u{5}'

///|
/// 小文字の綴り `word` が、`Sources` の `names` の語か。
pub fn Dictionary::is_name(self : Dictionary, word : String) -> Bool {
  !(self.special(NAME, word) is [])
}

///|
/// 先頭に `kind` を付けた見出し `word` の語
fn Dictionary::special(
  self : Dictionary,
  kind : Char,
  word : String,
) -> Array[Token] {
  self
  .advance(self.japanese(), kind)
  .bind(prefix => self.advance_all(prefix, word.iter()))
  .map_or([], prefix => self.tokens(prefix))
}

///|
/// 見出しの `depth` 番目のコード単位。見出しがそこで終わっていれば -1。
fn Dictionary::unit_at(self : Dictionary, key : Int32, depth : Int32) -> Int32 {
  let at = u32(self.bytes, self.key_offsets + key * 4) + depth
  if at < u32(self.bytes, self.key_offsets + key * 4 + 4) {
    u16(self.bytes, self.key_text + at * 2)
  } else {
    -1
  }
}

///|
/// `[start, end)` で、`depth` 番目のコード単位が `unit` 以上になる最初の見出し
fn Dictionary::lower_bound(
  self : Dictionary,
  prefix : Prefix,
  unit : Int32,
) -> Int32 {
  let mut low = prefix.start
  let mut high = prefix.end
  while low < high {
    let middle = low + (high - low) / 2
    if self.unit_at(middle, prefix.depth) < unit {
      low = middle + 1
    } else {
      high = middle
    }
  }
  low
}

///|
/// 1 文字進める。続く見出しが無ければ None。BMP の外の文字は見出しに無い。
pub fn Dictionary::advance(
  self : Dictionary,
  prefix : Prefix,
  c : Char,
) -> Prefix? {
  let unit = c.to_int()
  let start = self.lower_bound(prefix, unit)
  if start == prefix.end || self.unit_at(start, prefix.depth) != unit {
    return None
  }
  let end = self.lower_bound({ ..prefix, start, }, unit + 1)
  Some({ start, end, depth: prefix.depth + 1, })
}

///|
pub fn Dictionary::advance_all(
  self : Dictionary,
  prefix : Prefix,
  chars : Iter[Char],
) -> Prefix? {
  let mut prefix = prefix
  for c in chars {
    guard self.advance(prefix, c) is Some(next) else { return None }
    prefix = next
  }
  Some(prefix)
}

///|
/// 見出しが `prefix` で始まる語の、最小のコスト。語が無ければ None。
pub fn Dictionary::lowest_cost(self : Dictionary, prefix : Prefix) -> Int32? {
  let start = u32(self.bytes, self.first_tokens + prefix.start * 4)
  let end = u32(self.bytes, self.first_tokens + prefix.end * 4)
  guard start < end else { return None }
  let mut lowest = @int.MAX_VALUE
  for token in start..<end {
    lowest = @cmp.minimum(lowest, u16(self.bytes, self.tokens + token * 6 + 4))
  }
  Some(lowest)
}

///|
/// 見出しがちょうど `prefix` の語
pub fn Dictionary::tokens(self : Dictionary, prefix : Prefix) -> Array[Token] {
  if prefix.depth == 0 || self.unit_at(prefix.start, prefix.depth) != -1 {
    return []
  }
  let first = u32(self.bytes, self.first_tokens + prefix.start * 4)
  let end = u32(self.bytes, self.first_tokens + prefix.start * 4 + 4)
  Array::makei(end - first, i => {
    let at = self.tokens + (first + i) * 6
    {
      left: PartOfSpeech(u16(self.bytes, at)),
      right: PartOfSpeech(u16(self.bytes, at + 2)),
      cost: u16(self.bytes, at + 4),
      surface: self.surface(first + i),
    }
  })
}

///|
/// `token` 番目の語の表記の長さ
fn Dictionary::surface_length(self : Dictionary, token : Int32) -> Int32 {
  let at = self.surface_offsets + token * 4
  u32(self.bytes, at + 4) - u32(self.bytes, at)
}

///|
/// `token` 番目の語の表記
fn Dictionary::surface(self : Dictionary, token : Int32) -> String {
  let from = u32(self.bytes, self.surface_offsets + token * 4)
  self.bytes.to_unchecked_string(
    offset=self.surface_text + from * 2,
    len=self.surface_length(token) * 2,
  )
}

///|
/// 見出しが `prefix` より長い語の表記を、コストが `max_cost` 以下のものから、コストの低い順に最大 `limit` 個返す。コストが同じなら、短い表記を先にする。
/// 見出しがちょうど `prefix` の語があれば、それよりコストの低い語だけを返す (`prod` → production、`implement` → 無し)。
pub fn Dictionary::completions(
  self : Dictionary,
  prefix : Prefix,
  limit : Int32,
  max_cost~ : Int32 = @int.MAX_VALUE,
) -> Array[String] {
  let typed = self.tokens(prefix)
  let typed_cost = typed.get(0).map_or(@int.MAX_VALUE, token => token.cost)
  let start = u32(self.bytes, self.first_tokens + prefix.start * 4)
  let end = u32(self.bytes, self.first_tokens + prefix.end * 4)
  // 順位と表記。順位は、コストと表記の長さ
  let found : Array[((Int32, Int32), String)] = []
  for token in (start + typed.length())..<end {
    let cost = u16(self.bytes, self.tokens + token * 6 + 4)
    let rank = (cost, self.surface_length(token))
    let at = found.search_by(entry => rank < entry.0).unwrap_or(found.length())
    if cost >= typed_cost || cost > max_cost || at == limit {
      continue
    }
    let surface = self.surface(token)
    // 品詞だけが違う語と、空白を省いた見出しの語
    if found.iter().any(entry => entry.1 == surface) {
      continue
    }
    found.insert(at, (rank, surface))
    found.truncate(limit)
  }
  found.map(entry => entry.1)
}
