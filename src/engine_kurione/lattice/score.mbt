///|
/// 直した打ち間違い 1 か所の減点。ラティスのコストに含む打ち間違いの確率だけでは、正しい打鍵を直す (「ぐえー」→「グレー」)。
/// 12 以下では、一覧に無い英単語 (`bcp`) を直すことが増える。上げるほど、直せる打ち間違いが減る。
pub const TYPO_PENALTY : Double = 14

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
    English | CorrectedEnglish =>
      dictionary.loanword(surface).unwrap_or(surface)
    Japanese | Modified | Corrected | Letter | Space => surface
  }
}

///|
/// zenz の対数確率に足す、語の点
pub fn Edge::bonus(self : Edge) -> Double {
  match self.kind {
    English => ENGLISH_BONUS
    Corrected => -TYPO_PENALTY
    CorrectedEnglish => ENGLISH_BONUS - TYPO_PENALTY
    Japanese | Modified | Pending | Letter | Space => 0
  }
}
