///|
/// 文頭から途中までの変換
priv struct Path {
  cost : Int32
  /// 最後の語の右品詞
  right : @dictionary.PartOfSpeech
  text : String
  /// 日本語の語はかな、英単語は `text` と同じ表記
  reading : String
  /// 含む英単語の数
  english : Int32
}

///|
/// 記号列の途中から `end` までの語
priv struct Edge {
  end : Int32
  token : @dictionary.Token
  reading : String
  english : Bool
}

///|
/// 各位置に残す、右品詞の種類の数。1 位だけを求めるなら 4〜8 で足りるが、zenz に渡す候補に正解を残すには足りない。
const BEAM : Int32 = 16

///|
/// 右品詞ごとに残す変換の数
const PATHS_PER_PART : Int32 = 8

///|
/// 辞書に無い文字のコスト。小文字の英字は、ほとんどがローマ字の打ち間違いか打ちかけなので、ほかの解釈があれば負けるようにする。
const UNLISTED_LOWERCASE_COST : Int32 = 20000

///|
const UNLISTED_KANA_COST : Int32 = 12000

///|
/// 大文字・数字・記号は、ほかに解釈が無い。
const UNLISTED_SYMBOL_COST : Int32 = 3000

///|
/// 一覧に無い、大文字で始まる綴りのコスト。一覧の語より高くし、短い綴りの後に日本語が続く読みと比べられるように長さに比例させる。
const CAPITALIZED_COST : Int32 = 4000

///|
const CAPITALIZED_LETTER_COST : Int32 = 900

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
    english: false,
  }
  let c = symbols[at]
  let edges = @romaji.units(symbols, at).map(unit => {
    edge(unit.length, unit.kana, parts.noun, UNLISTED_KANA_COST)
  })
  edges.push(
    match c {
      'a'..<='z' => edge(1, c.to_string(), parts.noun, UNLISTED_LOWERCASE_COST)
      'A'..<='Z' => edge(1, c.to_string(), parts.letter, UNLISTED_SYMBOL_COST)
      '0'..<='9' => edge(1, c.to_string(), parts.number, UNLISTED_SYMBOL_COST)
      _ => edge(1, c.to_string(), parts.symbol, UNLISTED_SYMBOL_COST)
    },
  )
  if c.is_ascii_uppercase() {
    for length = 2
        at + length <= symbols.length() &&
       symbols[at + length - 1].is_ascii_alphabetic()
        length = length + 1 {
      edges.push({
        ..edge(
          length,
          String::from_array(symbols[at:at + length]),
          parts.noun,
          CAPITALIZED_COST + CAPITALIZED_LETTER_COST * length,
        ),
        english: true,
      })
    }
  }
  edges
}

///|
/// `at` から始まる語すべて
fn edges(
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  at : Int32,
) -> Array[Edge] {
  let edges = unlisted(dictionary, symbols, at)
  let stack = [(at, dictionary.japanese(), "")]
  while stack.pop() is Some((position, prefix, reading)) {
    for token in dictionary.tokens(prefix) {
      edges.push({ end: position, token, reading, english: false, })
    }
    if position < symbols.length() {
      for unit in @romaji.units(symbols, position) {
        if advance_all(dictionary, prefix, unit.kana) is Some(next) {
          stack.push((position + unit.length, next, "\{reading}\{unit.kana}"))
        }
      }
    }
  }
  let mut prefix = dictionary.english()
  for end = at; prefix is Some(p); end = end + 1 {
    for token in dictionary.tokens(p) {
      let surface = as_typed(token.surface, symbols[at:end])
      edges.push({
        end,
        token: { ..token, surface, },
        reading: surface,
        english: true,
      })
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
/// 小文字だけの語は、大文字で打鍵された文字を大文字にする (`Open`)。大文字を含む語の表記は、打鍵によらず一覧のとおり。
/// `Quizlet` の `zl` のように、打鍵が記号に置き換わる語は、文字が対応しないので一覧のとおりにする。
fn as_typed(surface : String, typed : ArrayView[Char]) -> String {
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
/// コストの低い順に並べ、同じ文字列は先頭だけを残して、最大 `limit` 個にする。
fn best(paths : Array[Path], limit : Int32) -> Array[Path] {
  paths.sort_by((a, b) => a.cost.compare(b.cost))
  let kept : Array[Path] = []
  for path in paths {
    if kept.length() == limit {
      break
    }
    if !kept.iter().any(k => k.text == path.text) {
      kept.push(path)
    }
  }
  kept
}

///|
/// 同じ位置に届いた変換を、右品詞ごとに絞る。
fn prune(paths : Array[Path]) -> Array[Path] {
  let groups : Map[@dictionary.PartOfSpeech, Array[Path]] = Map([])
  for path in paths {
    match groups.get(path.right) {
      Some(group) => group.push(path)
      None => groups[path.right] = [path]
    }
  }
  let groups = groups.values().map(g => best(g, PATHS_PER_PART)).to_array()
  groups.sort_by((a, b) => a[0].cost.compare(b[0].cost))
  let kept = []
  for group in groups.iter().take(BEAM) {
    kept.append(group)
  }
  kept
}

///|
/// 記号列全体の変換を、コストの低い順に最大 `limit` 個返す。`symbols` が空でなければ、必ず 1 個以上ある。
fn search(
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  limit : Int32,
) -> Array[Path] {
  let reached : Array[Array[Path]] = Array::makei(symbols.length() + 1, _ => [])
  reached[0].push({
    cost: 0,
    right: @dictionary.boundary,
    text: "",
    reading: "",
    english: 0,
  })
  for at in 0..<symbols.length() {
    let paths = prune(reached[at])
    reached[at] = []
    if paths is [] {
      continue
    }
    // 左品詞ごとの、連接コストを足した変換
    let joined : Map[@dictionary.PartOfSpeech, Array[Path]] = Map([])
    for edge in edges(dictionary, symbols, at) {
      let { left, right, cost, surface, } = edge.token
      let before = joined.get_or_init(left, () => {
        best(
          paths.map(path => {
            ..path,
            cost: path.cost + dictionary.connection(path.right, left),
          }),
          PATHS_PER_PART,
        )
      })
      for path in before {
        reached[edge.end].push({
          cost: path.cost + cost,
          right,
          text: "\{path.text}\{surface}",
          reading: "\{path.reading}\{edge.reading}",
          english: path.english + (if edge.english { 1 } else { 0 }),
        })
      }
    }
  }
  best(
    reached[symbols.length()].map(path => {
      ..path,
      cost: path.cost + dictionary.connection(path.right, @dictionary.boundary),
    }),
    limit,
  )
}
