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
/// zenz の対数確率に対する、ラティスのコストの重み。Mozc のコストの単位 (-500 log 確率) を含む。
const COST_WEIGHT : Double = 0.6 / 500

///|
/// 英単語 1 語への加点。zenz は、英字で書いた語の確率を低く見積もる。
/// 2.5〜4 では正解が変わらない。下げると `radio` がラヂオに、上げるとペンが `pen` になる。計算誤差で順位が変わらないように、両端から離す。
const ENGLISH_BONUS : Double = 3

///|
/// 変換結果を良い順に返す。`unfinished` は、打ちかけの入力かどうか。
fn Kurione::rank(
  self : Kurione,
  input : @engine.Input,
  unfinished~ : Bool,
) -> Array[Path] raise @engine.EngineError {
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
    return found
  }
  let words = paths.map(path => path.words.to_array())
  // 打ちかけのローマ字は、その前の変換の点を変えるので採点させない
  let texts = words.map(words => {
    words
    .iter()
    .filter(word => !(word.kind is Pending))
    .map(word => word.token.surface)
    .join("")
  })
  let scores = self.zenz.score(input.left, texts) catch {
    // zenz の文脈長に収まらない長文は、ラティスの順のまま返す
    TooLong => return found
    error => raise EngineError("zenz: \{error}")
  }
  let ranked = paths.mapi((i, path) => {
    let bonus = words[i].fold(init=0.0, (bonus, word) => {
      match word.kind {
        English => bonus + ENGLISH_BONUS
        Corrected => bonus - TYPO_PENALTY
        Japanese | Pending | Letter => bonus
      }
    })
    (scores[i] - path.cost.to_double() * COST_WEIGHT + bonus, path)
  })
  ranked.sort_by((a, b) => b.0.compare(a.0))
  let rest = found[scored:]
    .iter()
    .filter(path => !corrected.iter().any(c => c.text == path.text))
  [..ranked.map(r => r.1), ..rest]
}

///|
pub impl @engine.Engine for Kurione with fn reading(self, input) {
  self.rank(input, unfinished=true).get(0).map_or("", path => path.reading())
}

///|
pub impl @engine.Engine for Kurione with fn live(self, input) {
  match self.rank(input, unfinished=true) {
    [path, ..] => { text: path.text, ends: path.ends(), suggestions: [], }
    [] => { text: "", ends: [], suggestions: [], }
  }
}

///|
pub impl @engine.Engine for Kurione with fn convert(self, input) {
  let kana = @romaji.to_kana(input.symbols.to_array())
  match self.rank(input, unfinished=false).map(path => path.text) {
    [first, .. rest] =>
      @engine.Candidates::plain(
        first,
        if first == kana || rest.contains(kana) {
          rest.to_owned()
        } else {
          [..rest, kana]
        },
      )
    [] => @engine.Candidates::plain(kana, [])
  }
}

///|
pub impl @engine.Engine for Kurione with fn accepted(_, _, _) {
  ()
}

///|
pub impl @engine.Engine for Kurione with fn is_english(self, word, unfinished~) {
  self.search.dictionary.is_english(word, unfinished~)
}
