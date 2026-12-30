///|
/// 辞書のラティスで変換の候補を作り、zenz で並べ替えるエンジン
struct Kurione {
  search : Search
  zenz : @zenz.Zenz
}

///|
pub fn Kurione::load(
  dictionary~ : @dictionary.Dictionary,
  model~ : String,
  names~ : Bool,
) -> Kurione raise {
  { search: Search::new(dictionary, names~), zenz: @zenz.Zenz::load(model), }
}

///|
/// zenz に採点させる候補の最大の数。
/// `COST_GAP` と合わせて 8 → 16 → 24 個で、6303 問の正解は 5043 → 5069 → 5081 問、応答時間は平均 26 → 26 → 31 ms、p95 は 50 → 65 → 82 ms (Ryzen 7 7735HS で実測。8 個は `COST_GAP` なし)
const CANDIDATES : Int32 = 16

///|
/// 1 位の候補とのラティスのコストの差がこれを超える候補は、zenz の点で逆転することがほとんど無いので、採点せずに候補の一覧の後ろに置く。
/// `CANDIDATES` が 24 個のとき、省かなければ選ばれていた候補を省くのは、6270 回の変換のうち 45 回
const COST_GAP : Int32 = 2500

///|
/// `CANDIDATES` とは別に zenz に採点させる、打ち間違いを直した候補の数。`CANDIDATES` との合計は、llama.c の `MAX_TEXTS` まで。
const CORRECTED_CANDIDATES : Int32 = 4

///|
/// 1 つの文で直す打ち間違いの数
const TYPOS : Int32 = 2

///|
/// 直した打ち間違い 1 か所の減点。ラティスのコストに含む打ち間違いの確率だけでは、正しい打鍵を直す (「ぐえー」→「グレー」)。
/// 12 以下では、一覧に無い英単語 (`bcp`) を直すことが増える。上げるほど、直せる打ち間違いが減る。
const TYPO_PENALTY : Double = 14

///|
/// 変換キーを押したときに zenz に採点させる、1 位の 1 か所だけを替えた候補の数。
/// `meltype/benchmark` の 575 問のうち、先頭から 10 個に正解があるのは、0 個で 517 問、12 個で 532 問、57 個で 538 問。1 個につき 6 ms かかる (Ryzen 7 7735HS)。
const VARIANTS : Int32 = 12

///|
/// `VARIANTS` の続きの、採点せずに候補の一覧の後ろに置く数。
/// `meltype/benchmark` の 575 問のうち、一覧に正解がある問題は、`PAIRS` と合わせて 540 → 560 問になる。上位の順位は変わらない。
const UNSCORED_VARIANTS : Int32 = 48

///|
/// 1 位の 2 か所を替えた候補の最大の数
const PAIRS : Int32 = 16

///|
/// 一度に採点させる数の上限。llama.c の `MAX_TEXTS`
const BATCH : Int32 = 20

///|
/// zenz の対数確率に対する、ラティスのコストの重み。Mozc のコストの単位 (-500 log 確率) を含む。
const COST_WEIGHT : Double = 0.6 / 500

///|
/// 英単語 1 語への加点。zenz は、英字で書いた語の確率を低く見積もる。
/// 2.5〜4 では正解が変わらない。下げると `radio` がラヂオに、上げるとペンが `pen` になる。計算誤差で順位が変わらないように、両端から離す。
const ENGLISH_BONUS : Double = 3

///|
/// zenz の点とラティスのコストを合わせた、`paths` それぞれの点。互いの比較にだけ使える。zenz の文脈長に収まらなければ None
fn Kurione::score(
  self : Kurione,
  left : String,
  paths : Array[Path],
) -> Array[Double]? raise @engine.EngineError {
  let words = paths.map(path => path.words.to_array())
  // 打ちかけのローマ字は、その前の変換の点を変えるので採点させない
  let texts = words.map(words => {
    words
    .iter()
    .filter(word => !(word.kind is Pending))
    .map(word => word.token.surface)
    .join("")
  })
  let scores = self.zenz.score(left, texts) catch {
    TooLong => return None
    error => raise EngineError("zenz: \{error}")
  }
  let points = paths.mapi((i, path) => {
    let bonus = words[i].fold(init=0.0, (bonus, word) => {
      match word.kind {
        English => bonus + ENGLISH_BONUS
        Corrected => bonus - TYPO_PENALTY
        CorrectedEnglish => bonus + ENGLISH_BONUS - TYPO_PENALTY
        Japanese | Pending | Letter => bonus
      }
    })
    scores[i] - path.cost.to_double() * COST_WEIGHT + bonus
  })
  Some(points)
}

///|
priv struct Ranked {
  /// 良い順に並べた変換と、その点
  scored : Array[(Double, Path)]
  /// 採点していない変換。コストの低い順
  rest : Array[Path]
}

///|
fn Ranked::best(self : Ranked) -> Path? {
  match self {
    { scored: [(_, path), ..], .. } | { rest: [path, ..], .. } => Some(path)
    _ => None
  }
}

///|
/// 変換結果を返す。`unfinished` は、打ちかけの入力かどうか。
fn Kurione::rank(
  self : Kurione,
  input : @engine.Input,
  unfinished~ : Bool,
) -> Ranked raise @engine.EngineError {
  let symbols = input.symbols.to_array()
  let found = self.search.run(symbols, CANDIDATES, left=input.left, unfinished~)
  // コストの低い順に並んでいる
  let scored = found
    .search_by(path => path.cost - found[0].cost > COST_GAP)
    .unwrap_or(found.length())
  let typed = found[:scored].to_owned()
  let corrected = self.search.correct(
    typed,
    CORRECTED_CANDIDATES,
    typos=TYPOS,
    typos_end=typos_end(symbols, unfinished~),
  )
  let paths = [..typed, ..corrected]
  if paths.length() <= 1 {
    return { scored: [], rest: found, }
  }
  match self.score(input.left, paths) {
    // zenz の文脈長に収まらない長文は、ラティスの順のまま返す
    None => { scored: [], rest: found, }
    Some(points) => {
      let ranked = paths.mapi((i, path) => (points[i], path))
      ranked.sort_by((a, b) => b.0.compare(a.0))
      let rest = found[scored:]
        .iter()
        .filter(path => !corrected.iter().any(c => c.text == path.text))
      { scored: ranked, rest: rest.to_array(), }
    }
  }
}

///|
/// 1 位の `best` の 1 か所だけを替えた変換。`Ranked` の点は、`best` に対する点の差
fn Kurione::variants(
  self : Kurione,
  left : String,
  best : Path,
  known : Array[Path],
) -> Ranked raise @engine.EngineError {
  let scored = []
  let found = self.search.variants(best, known, VARIANTS + UNSCORED_VARIANTS)
  let scored_count = @cmp.minimum(found.length(), VARIANTS)
  let mut variants = found[:scored_count]
  while !(variants is []) {
    // 点は、同時に採点した変換とだけ比べられる
    let paths : Array[Path] = []
    let indices = []
    let index = (path : Path) => {
      paths
      .search_by(p => p.text == path.text)
      .unwrap_or_else(() => {
        paths.push(path)
        paths.length() - 1
      })
    }
    while variants is [variant, .. rest] && paths.length() + 2 <= BATCH {
      indices.push((index(variant.part), index(variant.original), variant.path))
      variants = rest
    }
    guard self.score(left, paths) is Some(points) else { break }
    for entry in indices {
      let (part, original, path) = entry
      scored.push((points[part] - points[original], path))
    }
  }
  let rest = found[scored_count - variants.length():].iter()
  { scored, rest: rest.map(variant => variant.path).to_array(), }
}

///|
/// `texts` は、`best` を替えた文字列と、`best` に対する点の差。`best` の別の場所を替えた 2 つを合わせた文字列を、点の良い順に最大 `PAIRS` 個返す。
/// 離れた場所の点の差は互いにほとんど影響しないので、和を点とみなし、採点しない。
fn pairs(
  best : String,
  texts : Array[(Double, String)],
) -> Array[(Double, String)] {
  let chars = best.to_array()
  // 替えた範囲の、`best` での始まりと終わり・替えた後の文字列
  let edits = texts.map(entry => {
    let (point, text) = entry
    let text = text.to_array()
    let shorter = @cmp.minimum(chars.length(), text.length())
    let mut start = 0
    while start < shorter && chars[start] == text[start] {
      start += 1
    }
    let mut same = 0
    while same < shorter - start &&
          chars[chars.length() - 1 - same] == text[text.length() - 1 - same] {
      same += 1
    }
    let replaced = text[start:text.length() - same]
    (point, start, chars.length() - same, replaced)
  })
  let found = []
  for a in edits {
    for b in edits {
      let (first, start, end, replaced) = a
      let (second, next_start, next_end, next_replaced) = b
      if end < next_start {
        let text = String::from_array(
          [
            ..chars[:start],
            ..replaced,
            ..chars[end:next_start],
            ..next_replaced,
            ..chars[next_end:],
          ],
        )
        found.push((first + second, text))
      }
    }
  }
  found.sort_by((a, b) => b.0.compare(a.0))
  let seen = Set::from_iter(texts.iter().map(entry => entry.1))
  found
  .iter()
  .filter(entry => seen.insert_and_check(entry.1))
  .take(PAIRS)
  .to_array()
}

///|
pub impl @engine.Engine for Kurione with fn reading(self, input) {
  self.rank(input, unfinished=true).best().map_or("", path => path.reading())
}

///|
pub impl @engine.Engine for Kurione with fn live(self, input) {
  match self.rank(input, unfinished=true).best() {
    Some(path) => { text: path.text, ends: path.ends(), suggestions: [], }
    None => { text: "", ends: [], suggestions: [], }
  }
}

///|
pub impl @engine.Engine for Kurione with fn convert(self, input) {
  let kana = @romaji.to_kana(input.symbols.to_array())
  let ranked = self.rank(input, unfinished=false)
  guard ranked.best() is Some(best) else {
    return @engine.Candidates::plain(kana, [])
  }
  let variants = self.variants(input.left, best, ranked.scored.map(r => r.1))
  let others = [
    ..ranked.scored.map(r => (r.0 - ranked.scored[0].0, r.1.text)),
    ..variants.scored.map(r => (r.0, r.1.text)),
  ]
  others.append(pairs(best.text, others))
  others.sort_by((a, b) => b.0.compare(a.0))
  let seen = Set::from_array([best.text])
  let rest = [
      ..others.map(r => r.1),
      ..ranked.rest.map(path => path.text),
      ..variants.rest.map(path => path.text),
    ]
    .iter()
    .filter(text => seen.insert_and_check(text))
    .to_array()
  if ![best.text, ..rest].contains(kana) {
    rest.push(kana)
  }
  @engine.Candidates::plain(best.text, rest)
}

///|
pub impl @engine.Engine for Kurione with fn accepted(_, _, _) {
  ()
}

///|
pub impl @engine.Engine for Kurione with fn is_english(self, word, unfinished~) {
  self.search.dictionary.is_english(word, unfinished~)
}
