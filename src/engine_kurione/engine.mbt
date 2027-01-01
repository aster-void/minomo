///|
/// 辞書のラティスで変換の候補を作り、zenz で並べ替えるエンジン
struct Kurione {
  dictionary : @dictionary.Dictionary
  /// 英単語を辞書の表記にするか
  names : Bool
  zenz : @zenz.Zenz
}

///|
pub fn Kurione::load(
  dictionary~ : @dictionary.Dictionary,
  model~ : String,
  names~ : Bool,
) -> Kurione raise {
  { dictionary, names, zenz: @zenz.Zenz::load(model), }
}

///|
/// `left` に続く打鍵が、英語の文の次の語か。空白を挟まずに英字に続く打鍵 (`Ruby on Rails` の後の `no`) は、日本語とみなす。
fn continues_sentence(left : String) -> Bool {
  !is_letter(left.iter().last()) && @english.is_in_sentence(left)
}

///|
pub impl @engine.Engine for Kurione with fn reading(self, input) {
  self.rank(input, unfinished=true).ranked
  .best()
  .map_or("", path => path.reading())
}

///|
pub impl @engine.Engine for Kurione with fn live(self, input) {
  let interpreted = self.rank(input, unfinished=true)
  guard interpreted.ranked.best() is Some(best) else {
    return { text: "", ends: [], others: [], suggestions: [], }
  }
  let scored = interpreted.ranked.scored.map(r => r.1.text)
  let texts = interpreted.list(best, scored, [])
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
pub impl @engine.Engine for Kurione with fn is_english(self, text) {
  english_words(self.dictionary, text.to_array(), 0, unfinished=false)
  is Some(_)
}
