///|
/// 辞書のラティスで変換の候補を作り、zenz で並べ替えるエンジン
struct Lattice {
  dictionary : @dictionary.Dictionary
  zenz : @zenz.Zenz
}

///|
pub fn Lattice::load(dictionary~ : String, model~ : String) -> Lattice raise {
  {
    dictionary: @dictionary.Dictionary::load(dictionary),
    zenz: @zenz.Zenz::load(model),
  }
}

///|
/// zenz に採点させる候補の数。12 に増やしても正解は増えず、応答だけが遅くなる。
const CANDIDATES : Int32 = 8

///|
/// zenz の対数確率に対する、ラティスのコストの重み。Mozc のコストの単位 (-500 log 確率) を含む。
const COST_WEIGHT : Double = 0.6 / 500

///|
/// 英単語 1 語への加点。zenz は、英字で書いた語の確率を低く見積もる。
/// 2.5〜4 では正解が変わらない。下げると `radio` がラヂオに、上げるとペンが `pen` になる。計算誤差で順位が変わらないように、両端から離す。
const ENGLISH_BONUS : Double = 3

///|
/// 変換結果を良い順に返す。
fn Lattice::rank(
  self : Lattice,
  input : @engine.Input,
) -> Array[Path] raise @engine.EngineError {
  let paths = search(self.dictionary, input.symbols.to_array(), CANDIDATES)
  if paths.length() <= 1 {
    return paths
  }
  let scores = self.zenz.score(input.left, paths.map(path => path.text)) catch {
    // zenz の文脈長に収まらない長文は、ラティスの順のまま返す
    TooLong => return paths
    error => raise EngineError("zenz: \{error}")
  }
  let ranked = paths.mapi((i, path) => {
    let score = scores[i] -
      path.cost.to_double() * COST_WEIGHT +
      path.english.to_double() * ENGLISH_BONUS
    (score, path)
  })
  ranked.sort_by((a, b) => b.0.compare(a.0))
  ranked.map(r => r.1)
}

///|
pub impl @engine.Engine for Lattice with fn reading(self, input) {
  self.rank(input).get(0).map_or("", path => path.reading)
}

///|
pub impl @engine.Engine for Lattice with fn live(self, input) {
  self.rank(input).get(0).map_or("", path => path.text)
}

///|
pub impl @engine.Engine for Lattice with fn convert(self, input) {
  let kana = @romaji.to_kana(input.symbols.to_array())
  match self.rank(input).map(path => path.text) {
    [first, .. rest] =>
      {
        first,
        rest: if first == kana || rest.contains(kana) {
          rest.to_owned()
        } else {
          [..rest, kana]
        },
      }
    [] => { first: kana, rest: [], }
  }
}

///|
pub impl @engine.Engine for Lattice with fn accepted(_, _, _) {
  ()
}
