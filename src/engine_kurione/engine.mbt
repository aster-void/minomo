///|
/// 辞書のラティスで変換の候補を作り、zenz で並べ替えるエンジン
struct Kurione {
  dictionary : @dictionary.Dictionary
  /// `/` の解釈ごとの探索。途中結果を次の打鍵に引き継ぐため、解釈ごとに分ける
  searches : (Search, Search)
  /// 直前の `rank` で決めた、`/` の解釈
  mut decided : Decided
  zenz : @zenz.Zenz
}

///|
pub fn Kurione::load(
  dictionary~ : @dictionary.Dictionary,
  model~ : String,
  names~ : Bool,
) -> Kurione raise {
  {
    dictionary,
    searches: (Search::new(dictionary, names~), Search::new(dictionary, names~)),
    decided: { left: "", symbols: [], separated: [], },
    zenz: @zenz.Zenz::load(model),
  }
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
/// 1 位と 2 位の点の差がこれ以下なら、違う所の読みを zenz に渡して比べ直す。
/// 6303 問の正解の増え方の試算は、1 で +44 問、3 で +50 問、8 で +51 問。上げるほど、比べ直す打鍵が増えて遅くなる。
const READING_GAP : Double = 3

///|
/// 比べ直すときに点の差に足す、読みを渡した対数確率の差の重み。
/// 6303 問の正解の増え方の試算は、0.5 で +42 問、0.75 で +50 問、1〜2 で +58〜62 問。上げるほど、かなのままの候補が選ばれやすい (1 で「食っとんねん」→「くっとんねん」)。
const READING_WEIGHT : Double = 0.75

///|
/// zenz に渡す、語の表記。zenz は、英単語の綴りから意味をほとんど読み取れず、`printer の紙` より `printer の上` の確率を高く見積もるので、
/// カタカナの語に替える。大文字を含む表記は、日本語の文章でも英字で書く名前なので替えない。
fn Kurione::spoken(self : Kurione, word : Edge) -> String {
  let { surface, .. } = word.token
  if word.kind is (English | CorrectedEnglish) &&
    self.dictionary.loanword(surface) is Some(katakana) {
    katakana
  } else {
    surface
  }
}

///|
/// zenz に渡す左文脈。英単語を `spoken` と同じように替える。
fn Kurione::spoken_left(self : Kurione, left : String) -> String {
  let chars = left.to_array()
  let out = StringBuilder()
  // 長い文章のすべてを調べないように、zenz が使う範囲に限る
  let mut at = @cmp.maximum(chars.length() - @zenz.LEFT_LENGTH, 0)
  while at < chars.length() {
    let start = at
    while is_letter(chars.get(at)) {
      at += 1
    }
    if at == start {
      out.write_char(chars[at])
      at += 1
    } else {
      let word = String::from_array(chars[start:at])
      out.write_string(self.dictionary.loanword(word).unwrap_or(word))
    }
  }
  out.to_string()
}

///|
/// zenz の点とラティスのコストを合わせた、`search` の結果 `paths` それぞれの点。互いの比較にだけ使える。zenz の文脈長に収まらなければ None
fn Kurione::score(
  self : Kurione,
  search : Search,
  paths : Array[Path],
) -> Array[Double]? raise @engine.EngineError {
  let (left, words) = search.scored_words(paths)
  // 打ちかけのローマ字は、その前の変換の点を変えるので採点させない
  let texts = words.map(words => {
    words
    .iter()
    .filter(word => !(word.kind is Pending))
    .map(word => self.spoken(word))
    .join("")
  })
  let scores = self.zenz.score(self.spoken_left(left), texts) catch {
    TooLong => return None
    error => raise EngineError("zenz: \{error}")
  }
  let points = paths.mapi((i, path) => {
    let bonus = words[i].fold(init=0.0, (bonus, word) => {
      match word.kind {
        English => bonus + ENGLISH_BONUS
        Corrected => bonus - TYPO_PENALTY
        CorrectedEnglish => bonus + ENGLISH_BONUS - TYPO_PENALTY
        Japanese | Modified | Pending | Letter | Space => bonus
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
/// 記号列 `symbols` をそのまま変換する。`unfinished` は、打ちかけの入力かどうか。`as_japanese` なら、左文脈が英語の文でも、日本語とも読める綴りを英単語とみなさない。
fn Kurione::rank_symbols(
  self : Kurione,
  search : Search,
  left : String,
  symbols : Array[Char],
  unfinished~ : Bool,
  as_japanese~ : Bool,
) -> Ranked raise @engine.EngineError {
  let found = search.run(
    symbols,
    CANDIDATES,
    left~,
    unfinished~,
    in_english=!as_japanese && continues_sentence(left),
  )
  // コストの低い順に並んでいる
  let scored = found
    .search_by(path => path.cost - found[0].cost > COST_GAP)
    .unwrap_or(found.length())
  let typed = found[:scored].to_owned()
  let corrected = search.correct(typed, CORRECTED_CANDIDATES, typos=TYPOS)
  let paths = [..typed, ..corrected]
  if paths.length() <= 1 {
    return { scored: [], rest: found, }
  }
  match self.score(search, paths) {
    // zenz の文脈長に収まらない長文は、ラティスの順のまま返す
    None => { scored: [], rest: found, }
    Some(points) => {
      let ranked = paths.mapi((i, path) => (points[i], path))
      ranked.sort_by((a, b) => b.0.compare(a.0))
      self.compare_readings(search, ranked)
      let rest = found[scored:]
        .iter()
        .filter(path => !corrected.iter().any(c => c.text == path.text))
      { scored: ranked, rest: rest.to_array(), }
    }
  }
}

///|
/// `left` に続く打鍵が、英語の文の次の語か。空白を挟まずに英字に続く打鍵 (`Ruby on Rails` の後の `no`) は、日本語とみなす。
fn continues_sentence(left : String) -> Bool {
  !is_letter(left.iter().last()) && @english.is_in_sentence(left)
}

///|
/// 点の近い 1 位と 2 位を、違う所の読みを zenz に渡して比べ、2 位が上回れば入れ替える。
///
/// 文全体の読みでなく違う所の読みだけを渡すので、続きを打っても、違う所が同じなら読みを渡した点は変わらず、zenz の計算も済んでいる。
/// 3 位以下も比べると、正解はわずかに増えるが、打鍵ごとの表示の書き換わりも増える。
fn Kurione::compare_readings(
  self : Kurione,
  search : Search,
  ranked : Array[(Double, Path)],
) -> Unit raise @engine.EngineError {
  guard ranked is [(best, first), (next, second), ..] &&
    best - next <= READING_GAP &&
    search.scored_words([first, second]) is (left, [first_words, second_words]) &&
    Difference::between(first_words, second_words, word => self.spoken(word))
    is Some({ before, reading, texts, }) &&
    // zenz は、カタカナで渡した読みをそのまま写した表記の確率を高く見積もる (「査収」→「サ終」)
    count_katakana(texts.1) <= count_katakana(texts.0) else {
    return
  }
  let katakana = @romaji.to_katakana(reading)
  let left = self.spoken_left(left)
  let scores = self.zenz.score_reading(left, before~, katakana~, [
    texts.0,
    texts.1,
  ]) catch {
    TooLong => return
    error => raise EngineError("zenz: \{error}")
  }
  let next = next + (scores[1] - scores[0]) * READING_WEIGHT
  if next > best {
    ranked[0] = (next, second)
    ranked[1] = (best, first)
  }
}

///|
fn count_katakana(text : String) -> Int32 {
  text.iter().filter(c => c is ('ァ'..<='ヺ')).count()
}

///|
/// 1 位の `best` の 1 か所だけを替えた変換。`Ranked` の点は、`best` に対する点の差
fn Kurione::variants(
  self : Kurione,
  search : Search,
  best : Path,
  known : Array[Path],
) -> Ranked raise @engine.EngineError {
  let scored = []
  let found = search.variants(best, known, VARIANTS + UNSCORED_VARIANTS)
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
    guard self.score(search, paths) is Some(points) else { break }
    for entry in indices {
      let (part, original, path) = entry
      scored.push((points[part] - points[original], path))
    }
  }
  let rest = found[scored_count - variants.length():].iter()
  { scored, rest: rest.map(variant => variant.path).to_array(), }
}

///|
/// `best` の漢数字を算用数字に替えた変換と、`best` に対する点の差。助数詞の付いた漢数字が無ければ空
fn Kurione::arabic(
  self : Kurione,
  search : Search,
  best : Path,
) -> Array[(Double, String)] raise @engine.EngineError {
  guard best.with_arabic_numerals(self.dictionary) is Some(arabic) &&
    self.score(search, [best, arabic]) is Some([point, arabic_point]) else {
    return []
  }
  [(arabic_point - point, arabic.text)]
}

///|
/// 打鍵の全体が 1 つの英単語 (`made`) なら、打鍵のままにした変換と、`best` に対する点の差。
/// 2 文字以下の語 (`go`) は、同音の漢字 (`五`・`碁`) を選ぶ妨げになるので除く。
fn Kurione::as_english(
  self : Kurione,
  search : Search,
  best : Path,
) -> Array[(Double, String)] raise @engine.EngineError {
  let { dictionary, symbols, .. } = search
  guard english_words(dictionary, symbols, 0, unfinished=false)
    is Some([{ start: 0, end, .. }]) &&
    end == symbols.length() &&
    end >= 3 else {
    return []
  }
  let english = empty.append_word(
    dictionary,
    literal(dictionary, symbols, 0, end),
  )
  guard self.score(search, [best, english]) is Some([point, english_point]) else {
    return []
  }
  [(english_point - point, english.text)]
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
  self.rank(input, unfinished=true).ranked
  .best()
  .map_or("", path => path.reading())
}

///|
pub impl @engine.Engine for Kurione with fn live(self, input) {
  let { search, ranked, others: interpretations, .. } = self.rank(
    input,
    unfinished=true,
  )
  guard ranked.best() is Some(best) else {
    return { text: "", ends: [], others: [], suggestions: [], }
  }
  let texts = ranked.arrange(
    [
      best.text,
      ..search.completions(best),
      ..interpretations,
      ..ranked.scored.map(r => r.1.text),
      ..ranked.rest.map(path => path.text),
      search.kana(),
    ],
  )
  let others = texts[1:].iter().map(@engine.Candidate::plain).to_array()
  { text: best.text, ends: best.ends(), others, suggestions: [], }
}

///|
pub impl @engine.Engine for Kurione with fn convert(self, input) {
  let texts = self.candidates(input, as_japanese=false)
  // 英単語だけの打鍵には、ほかの候補が無い
  let texts = if continues_sentence(input.left) {
    [..texts, ..self.candidates(input, as_japanese=true)]
  } else {
    texts
  }
  let seen = Set([])
  let texts = texts.filter(text => seen.insert_and_check(text))
  @engine.Candidates::plain(texts[0], texts[1:].to_owned())
}

///|
/// 変換の候補。空にはならない。
fn Kurione::candidates(
  self : Kurione,
  input : @engine.Input,
  as_japanese~ : Bool,
) -> Array[String] raise @engine.EngineError {
  let { search, ranked, others: interpretations, .. } = self.rank(
    input,
    unfinished=false,
    as_japanese~,
  )
  let kana = search.kana()
  guard ranked.best() is Some(best) else { return [kana] }
  let variants = self.variants(search, best, ranked.scored.map(r => r.1))
  let others = [
    ..self.arabic(search, best),
    ..self.as_english(search, best),
    ..ranked.scored.map(r => (r.0 - ranked.scored[0].0, r.1.text)),
    ..variants.scored.map(r => (r.0, r.1.text)),
  ]
  others.append(pairs(best.text, others))
  others.sort_by((a, b) => b.0.compare(a.0))
  ranked.arrange(
    [
      best.text,
      ..search.completions(best),
      ..interpretations,
      ..others.map(r => r.1),
      ..ranked.rest.map(path => path.text),
      ..variants.rest.map(path => path.text),
      kana,
    ],
  )
}

///|
pub impl @engine.Engine for Kurione with fn accepted(_, _, _) {
  ()
}

///|
pub impl @engine.Engine for Kurione with fn is_english(self, text) {
  english_words(self.dictionary, text.to_array(), 0, unfinished=false)
  is Some(_)
}
