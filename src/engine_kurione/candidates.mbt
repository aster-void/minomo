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
/// 1 位から並べた候補 `texts` の、重複を除く。1 位が打鍵のとおりなら、濁点・半濁点・小書きの付け忘れを補った変換のうち最も良いものを、3 番目までに移す。
/// 2 番目に移すと、1 位がかなのままの語 (`やつ`) で、変換キーを押すと補った変換 (`やっ`) になる。
fn Ranked::arrange(self : Ranked, texts : Array[String]) -> Array[String] {
  let seen = Set([])
  let unique = texts.filter(text => seen.insert_and_check(text))
  let paths = [..self.scored.map(r => r.1), ..self.rest]
  if self.best() is Some({ is_modified: false, .. }) &&
    paths.iter().find_first(path => path.is_modified) is Some({ text, .. }) &&
    unique.search(text) is Some(at) &&
    at > 2 {
    unique.insert(2, unique.remove(at))
  }
  unique
}

///|
/// 候補の一覧。`scored` は良い順に並べた候補で、`unscored` は採点していない候補のうち `ranked` に無いもの
fn Interpreted::list(
  self : Interpreted,
  best : Path,
  scored : Array[String],
  unscored : Array[String],
) -> Array[String] {
  let { lattice, ranked, others, .. } = self
  ranked.arrange(
    [
      best.text,
      ..lattice.completions(best),
      ..others,
      ..scored,
      ..ranked.rest.map(path => path.text),
      ..unscored,
      lattice.kana(),
    ],
  )
}

///|
/// 1 位の `best` の 1 か所だけを替えた変換。`Ranked` の点は、`best` に対する点の差
fn Kurione::variants(
  self : Kurione,
  lattice : Lattice,
  best : Path,
  known : Array[Path],
) -> Ranked raise @engine.EngineError {
  let scored = []
  let found = lattice.variants(best, known, VARIANTS + UNSCORED_VARIANTS)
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
    guard self.score(lattice, paths) is Some(points) else { break }
    for entry in indices {
      let (part, original, path) = entry
      scored.push((points[part] - points[original], path))
    }
  }
  let rest = found[scored_count - variants.length():].iter()
  { scored, rest: rest.map(variant => variant.path).to_array(), }
}

///|
/// 1 位の変換の全体を書き換えた候補を作るルール。書き換えるものが無ければ None
let rewrites : ReadOnlyArray[(Lattice, Path) -> Path?] = [
  arabic_numerals, typed_english,
]

///|
/// 打鍵の全体が 1 つの英単語 (`made`) なら、打鍵のままにした変換。
/// 2 文字以下の語 (`go`) は、同音の漢字 (`五`・`碁`) を選ぶ妨げになるので除く。
fn typed_english(lattice : Lattice, _ : Path) -> Path? {
  let { dictionary, symbols, .. } = lattice
  let end = symbols.length()
  guard end >= 3 &&
    english_words(dictionary, symbols, 0, unfinished=false)
    is Some([{ start: 0, end: word_end, .. }]) &&
    word_end == end else {
    return None
  }
  Some(empty.append_word(dictionary, literal(dictionary, symbols, 0, end)))
}

///|
/// `rewrites` で作った候補と、`best` に対する点の差
fn Kurione::rewritten(
  self : Kurione,
  lattice : Lattice,
  best : Path,
) -> Array[(Double, String)] raise @engine.EngineError {
  let paths = rewrites.iter().filter_map(rule => rule(lattice, best)).to_array()
  guard !(paths is []) &&
    self.score(lattice, [best, ..paths]) is Some([point, .. points]) else {
    return []
  }
  paths.mapi((i, path) => (points[i] - point, path.text))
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
/// 変換の候補。空にはならない。
fn Kurione::candidates(
  self : Kurione,
  input : @engine.Input,
  as_japanese~ : Bool,
) -> Array[String] raise @engine.EngineError {
  let interpreted = self.rank(input, unfinished=false, as_japanese~)
  let { lattice, ranked, .. } = interpreted
  guard ranked.best() is Some(best) else { return [lattice.kana()] }
  let variants = self.variants(lattice, best, ranked.scored.map(r => r.1))
  let scored = [
    ..self.rewritten(lattice, best),
    ..ranked.scored.map(r => (r.0 - ranked.scored[0].0, r.1.text)),
    ..variants.scored.map(r => (r.0, r.1.text)),
  ]
  scored.append(pairs(best.text, scored))
  scored.sort_by((a, b) => b.0.compare(a.0))
  interpreted.list(
    best,
    scored.map(r => r.1),
    variants.rest.map(path => path.text),
  )
}
