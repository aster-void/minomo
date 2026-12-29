///|
/// 辞書のラティスで変換の候補を作り、zenz で並べ替えるエンジン
struct Kurione {
  search : Search
  zenz : @zenz.Zenz
}

///|
pub fn Kurione::load(dictionary~ : String, model~ : String) -> Kurione raise {
  {
    search: Search::new(@dictionary.Dictionary::load(dictionary)),
    zenz: @zenz.Zenz::load(model),
  }
}

///|
/// zenz に採点させる候補の数。12 に増やしても正解は増えず、応答だけが遅くなる。
const CANDIDATES : Int32 = 8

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
  let typed = self.search.run(symbols, CANDIDATES, left=input.left, unfinished~)
  let corrected = self.search.correct(
    typed,
    CORRECTED_CANDIDATES,
    typos=TYPOS,
    typos_end=typos_end(symbols, unfinished~),
  )
  let paths = [..typed, ..corrected]
  if paths.length() <= 1 {
    return paths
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
    TooLong => return typed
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
  ranked.map(r => r.1)
}

///|
pub impl @engine.Engine for Kurione with fn reading(self, input) {
  self.rank(input, unfinished=true).get(0).map_or("", path => path.reading())
}

///|
pub impl @engine.Engine for Kurione with fn live(self, input) {
  match self.rank(input, unfinished=true) {
    [path, ..] => { text: path.text, ends: path.ends(), }
    [] => { text: "", ends: [], }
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
