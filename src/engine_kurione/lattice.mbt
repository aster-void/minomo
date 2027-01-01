///|
/// 左文脈と表記が同じ、固有名詞 (`齋藤`) とかなの語 (`たしかに`) の、下げるコスト
const SAME_AS_LEFT_COST : Int32 = 800

///|
/// 左文脈と表記を揃える、かなの語の最小の長さ。`あと`・`とき` のような短い語は、書く人の好みでなく文法で表記が変わる。
const SAME_AS_LEFT_KANA : Int32 = 3

///|
/// 記号列の、位置ごとの語のグラフ
priv struct Lattice {
  dictionary : @dictionary.Dictionary
  left : String
  symbols : Array[Char]
  /// 記号列を、打っている途中とみなすか
  unfinished : Bool
  /// 英単語を辞書の表記にするか
  names : Bool
  chunks : Array[Chunk]
  /// それぞれの位置から始まる、打鍵のとおりの語
  edges : Array[Array[Edge]]
}

///|
/// `in_english` は、記号列を英語の文の続きとみなすか。
fn Lattice::new(
  dictionary : @dictionary.Dictionary,
  symbols : Array[Char],
  left~ : String = "",
  unfinished~ : Bool = true,
  in_english~ : Bool = false,
  names~ : Bool = true,
) -> Lattice {
  let chunks = chunks(dictionary, symbols, unfinished~, in_english~)
  let found = []
  for chunk in chunks {
    for at in chunk.start..<chunk.end {
      let edges = edges(dictionary, symbols, at, chunk, unfinished~, names~)
      found.push(edges.map(edge => prefer_left(dictionary, left, edge)))
    }
    if chunk.end < symbols.length() {
      found.push([space(chunk.end)])
    }
  }
  if found is [first, ..] {
    found[0] = prefer_continuation(dictionary, left, symbols, first)
  }
  { dictionary, left, symbols, unfinished, names, chunks, edges: found, }
}

///|
/// 左文脈と同じ表記を優先する。
///
/// 対象は、文脈から表記が決まらない固有名詞と、かなで書くかどうかが書く人の好みになる語だけ。
/// 漢字の普通の語は、同音異義語 (`橋` と `箸`) を取り違えるので優先しない。
fn prefer_left(
  dictionary : @dictionary.Dictionary,
  left : String,
  edge : Edge,
) -> Edge {
  let surface = edge.token.surface
  let is_same = edge.kind is Japanese &&
    edge.correction is Typed &&
    (if dictionary.is_proper_noun(edge.token) {
      contains_name(left, surface)
    } else {
      surface.length() >= SAME_AS_LEFT_KANA &&
      surface.iter().all(c => c is ('ぁ'..<='ゖ' | 'ァ'..<='ヺ' | 'ー')) &&
      left.contains(surface)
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
    if !before.iter().last().map_or(false, @english.is_kanji) &&
      !after.get_char(0).map_or(false, @english.is_kanji) {
      return true
    }
    rest = after
  }
  false
}
