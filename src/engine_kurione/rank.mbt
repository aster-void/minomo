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
/// 同じ読みの表記違いが枠を埋めて、別の直し方 (`sre` の `それ`) が採点されないので、4 ではなく 12 にする。
const CORRECTED_CANDIDATES : Int32 = 12

///|
/// 1 つの文で直す打ち間違いの数
const TYPOS : Int32 = 2

///|
/// zenz の対数確率に対する、ラティスのコストの重み。Mozc のコストの単位 (-500 log 確率) を含む。
const COST_WEIGHT : Double = 0.6 / 500

///|
/// 1 位と 2 位の点の差がこれ以下なら、違う所の読みを zenz に渡して比べ直す。
/// 6303 問の正解の増え方の試算は、1 で +44 問、3 で +50 問、8 で +51 問。上げるほど、比べ直す打鍵が増えて遅くなる。
const READING_GAP : Double = 3

///|
/// 比べ直すときに点の差に足す、読みを渡した対数確率の差の重み。
/// 6303 問の正解の増え方の試算は、0.5 で +42 問、0.75 で +50 問、1〜2 で +58〜62 問。上げるほど、かなのままの候補が選ばれやすい (1 で「食っとんねん」→「くっとんねん」)。
const READING_WEIGHT : Double = 0.75

///|
/// zenz に渡す左文脈。英単語を `Edge::spoken` と同じように替える。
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
/// zenz の点とラティスのコストを合わせた、`lattice` の変換 `paths` それぞれの点。互いの比較にだけ使える。zenz の文脈長に収まらなければ None
fn Kurione::score(
  self : Kurione,
  lattice : Lattice,
  paths : Array[Path],
) -> Array[Double]? raise @engine.EngineError {
  let (left, words) = lattice.scored_words(paths)
  let texts = words.map(words => {
    words.iter().map(word => word.spoken(self.dictionary)).join("")
  })
  let scores = self.zenz.score(self.spoken_left(left), texts) catch {
    TooLong => return None
    error => raise EngineError("zenz: \{error}")
  }
  let points = paths.mapi((i, path) => {
    let bonus = words[i].fold(init=0.0, (sum, word) => sum + word.bonus())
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
/// `lattice` の変換を採点して並べる。
fn Kurione::rank_lattice(
  self : Kurione,
  lattice : Lattice,
) -> Ranked raise @engine.EngineError {
  let typed = lattice.typed()
  let found = lattice.best(typed[typed.length() - 1], CANDIDATES)
  // コストの低い順に並んでいる
  let scored = found
    .search_by(path => path.cost - found[0].cost > COST_GAP)
    .unwrap_or(found.length())
  let known = found[:scored].to_owned()
  let corrected = lattice.correct(
    typed,
    known,
    CORRECTED_CANDIDATES,
    typos=TYPOS,
  )
  let paths = [..known, ..corrected]
  if paths.length() <= 1 {
    return { scored: [], rest: found, }
  }
  match self.score(lattice, paths) {
    // zenz の文脈長に収まらない長文は、ラティスの順のまま返す
    None => { scored: [], rest: found, }
    Some(points) => {
      let ranked = paths.mapi((i, path) => (points[i], path))
      ranked.sort_by((a, b) => b.0.compare(a.0))
      self.compare_readings(lattice, ranked)
      let rest = found[scored:]
        .iter()
        .filter(path => !corrected.iter().any(c => c.text == path.text))
      { scored: ranked, rest: rest.to_array(), }
    }
  }
}

///|
/// 点の近い 1 位と 2 位を、違う所の読みを zenz に渡して比べ、2 位が上回れば入れ替える。
///
/// 文全体の読みでなく違う所の読みだけを渡すので、続きを打っても、違う所が同じなら読みを渡した点は変わらず、zenz の計算も済んでいる。
/// 3 位以下も比べると、正解はわずかに増えるが、打鍵ごとの表示の書き換わりも増える。
fn Kurione::compare_readings(
  self : Kurione,
  lattice : Lattice,
  ranked : Array[(Double, Path)],
) -> Unit raise @engine.EngineError {
  guard ranked is [(best, first), (next, second), ..] &&
    best - next <= READING_GAP &&
    lattice.scored_words([first, second]) is (left, [first_words, second_words]) &&
    Difference::between(first_words, second_words, word => {
      word.spoken(self.dictionary)
    })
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
  text.iter().filter(@chars.is_katakana).count()
}
