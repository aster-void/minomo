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
  guard is_letter(symbols.get(at)) && !@romaji.splits_kana(symbols, at) else {
    return []
  }
  let edges = []
  for i in at..<end {
    let c = symbols[i]
    let is_word = c.is_ascii_alphabetic() || c.is_ascii_digit()
    guard is_word || c is '-' else { break }
    if is_word &&
      !@romaji.splits_kana(symbols, i + 1) &&
      !@romaji.is_kana(symbols[at:i + 1]) {
      edges.push(literal(dictionary, symbols, at, i + 1))
    }
  }
  edges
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
