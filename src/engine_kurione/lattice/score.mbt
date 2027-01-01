///|
/// 直した打ち間違い 1 か所の減点。ラティスのコストに含む打ち間違いの確率だけでは、正しい打鍵を直す (「ぐえー」→「グレー」)。
/// 12 以下では、一覧に無い英単語 (`bcp`) を直すことが増える。上げるほど、直せる打ち間違いが減る。
pub const TYPO_PENALTY : Double = 14

///|
/// 濁点・半濁点・小書きの付け忘れを補った語の減点。ラティスのコストだけでは、打鍵どおりのかな (`足さない`) より、よく使う漢字 (`出さない`) が勝つ。
/// 2 では `たさないの` が `出さないの` に負け、2.5〜6 で回帰が変わらないので 3 にする。
const MODIFIED_PENALTY : Double = 3

///|
/// 英単語 1 語への加点。zenz は、英字で書いた語の確率を低く見積もる。
/// 2.5〜4 では正解が変わらない。下げると `radio` がラヂオに、上げるとペンが `pen` になる。計算誤差で順位が変わらないように、両端から離す。
const ENGLISH_BONUS : Double = 3

///|
/// zenz に渡す、語の表記。zenz は、英単語の綴りから意味をほとんど読み取れず、`printer の紙` より `printer の上` の確率を高く見積もるので、
/// カタカナの語に替える。大文字を含む表記は、日本語の文章でも英字で書く名前なので替えない。
/// 打ちかけのローマ字は、その前の変換の点を変えるので渡さない。
pub fn Edge::spoken(self : Edge, dictionary : @dictionary.Dictionary) -> String {
  let { surface, .. } = self.token
  match self.kind {
    Pending => ""
    English => dictionary.loanword(surface).unwrap_or(surface)
    Japanese | Symbol | Letter | Space => surface
  }
}

///|
/// zenz の対数確率に足す、語の点
pub fn Edge::bonus(self : Edge) -> Double {
  let bonus = match self.kind {
    English => ENGLISH_BONUS
    Japanese | Symbol | Pending | Letter | Space => 0
  }
  let penalty = match self.correction {
    Corrected => TYPO_PENALTY
    Modified => MODIFIED_PENALTY
    Typed => 0
  }
  bonus - penalty
}
