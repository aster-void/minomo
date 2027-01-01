///|
/// 語の終わりの種類。`border_cost` の行
#derive(Eq)
pub(all) enum Right {
  /// 語が無いか、空白
  Empty
  /// 日本語の語か記号
  Japanese
  /// 英字で終わる、日本語の語か記号 (`T` のような大文字 1 文字を含む)
  JapaneseLetter
  Corrected
  /// 打ち間違いを直した、英字で終わる語
  CorrectedLetter
  /// ほかに解釈が無い、小文字 1 文字
  Letter
  /// 2 文字以下の英単語
  ShortEnglish
  LongEnglish
}

///|
/// 語の始まりの種類。`border_cost` の列。英単語の大文字と小文字は、打鍵のとおり
#derive(Eq, Hash)
pub(all) enum Left {
  /// 日本語の語か記号
  Japanese
  /// 英字で始まる、日本語の語か記号
  JapaneseLetter
  Corrected
  /// 打ち間違いを直した、英字で始まる語
  CorrectedLetter
  Letter
  /// 複数形かもしれない `s` (`APIs`)
  PluralLetter
  /// 2 文字以下の、小文字で始まる英単語
  ShortEnglish
  LongEnglish
  /// 2 文字以下の、大文字で始まる英単語
  ShortCapitalized
  LongCapitalized
  /// 大文字だけの英単語 (`mRNA` の `RNA`)
  Uppercase
  /// 打ちかけのローマ字とも読める、区間の末尾の略語 (`友だch`・`これはts`)
  Abbreviation
}

///|
/// 一覧に無い英単語の一部を一覧の英単語とみなすこと (`dot` → dOT・`camel` → CAMEl) になる境界のコスト。ほかの解釈が無いことがあるので、禁止はしない。
pub const SPLIT_ENGLISH_COST : Int32 = 20000

///|
/// `Abbreviation` の前が日本語のときのコスト。打ちかけのローマ字の解釈と同じ高さになる。
const UNFINISHED_KANA_COST : Int32 = 16000

///|
/// 隣り合う語の、辞書の連接コストに足すコスト。None なら、つなげない。
///
/// 英字の隣の語の打ち間違いは直さない。直すと、一覧に無い英単語の続きが消える (`GitHub の actions` の `s`)。
pub fn border_cost(right : Right, left : Left) -> Int32? {
  match (right, left) {
    (
      JapaneseLetter
      | CorrectedLetter
      | Letter
      | ShortEnglish
      | LongEnglish,
      Corrected
      | CorrectedLetter,
    )
    | (
      Corrected
      | CorrectedLetter,
      JapaneseLetter
      | CorrectedLetter
      | Letter
      | PluralLetter
      | ShortEnglish
      | LongEnglish
      | ShortCapitalized
      | LongCapitalized
      | Uppercase
      | Abbreviation,
    ) => None
    (Letter, ShortEnglish | LongEnglish | Abbreviation)
    | (ShortEnglish | LongEnglish, Letter)
    | (
      ShortEnglish,
      ShortEnglish
      | LongEnglish
      | ShortCapitalized
      | LongCapitalized
      | Abbreviation,
    )
    | (LongEnglish, ShortEnglish | ShortCapitalized | Abbreviation) =>
      Some(SPLIT_ENGLISH_COST)
    (Japanese | JapaneseLetter, Abbreviation) => Some(UNFINISHED_KANA_COST)
    (Empty, _)
    | (_, Japanese)
    | (Japanese | Corrected, Corrected)
    | (Japanese, CorrectedLetter)
    | (Letter, Letter)
    | (Japanese | JapaneseLetter, JapaneseLetter | Letter)
    | (Letter | ShortEnglish | LongEnglish, JapaneseLetter)
    | (
      Japanese
      | JapaneseLetter
      | Letter
      | ShortEnglish
      | LongEnglish,
      PluralLetter
      | Uppercase,
    )
    | (
      Japanese
      | JapaneseLetter,
      ShortEnglish
      | LongEnglish
      | ShortCapitalized
      | LongCapitalized,
    )
    | (Letter, ShortCapitalized | LongCapitalized)
    | (LongEnglish, LongEnglish | LongCapitalized) => Some(0)
  }
}

///|
/// `ShortEnglish` の最大の長さ
const SHORT_ENGLISH : Int32 = 2

///|
pub fn Edge::right(self : Edge) -> Right {
  let surface = self.token.surface
  let ends_in_letter = @chars.is_letter(surface.get_char(surface.length() - 1))
  if self.correction is Corrected {
    return if ends_in_letter { CorrectedLetter } else { Corrected }
  }
  match self.kind {
    Space => Empty
    Letter => Letter
    English if surface.length() <= SHORT_ENGLISH => ShortEnglish
    English => LongEnglish
    Japanese | Symbol | Pending if ends_in_letter => JapaneseLetter
    Japanese | Symbol | Pending => Japanese
  }
}

///|
/// `symbols` の `at` から始まる語の `Left`。`unfinished` は、記号列が打っている途中か
pub fn Edge::left(
  self : Edge,
  symbols : ArrayView[Char],
  at : Int32,
  unfinished~ : Bool,
) -> Left {
  let surface = self.token.surface
  let starts_in_letter = @chars.is_letter(surface.get_char(0))
  if self.correction is Corrected {
    return if starts_in_letter { CorrectedLetter } else { Corrected }
  }
  match self.kind {
    Letter => if symbols[at] == 's' { PluralLetter } else { Letter }
    English => {
      let is_short = surface.length() <= SHORT_ENGLISH
      if symbols[at:self.end].iter().all(c => c.is_ascii_uppercase()) {
        Uppercase
      } else if unfinished &&
        symbols.get(self.end) is (None | Some(' ')) &&
        @romaji.is_pending(symbols[:self.end], at) {
        Abbreviation
      } else {
        match (symbols[at].is_ascii_uppercase(), is_short) {
          (true, true) => ShortCapitalized
          (true, false) => LongCapitalized
          (false, true) => ShortEnglish
          (false, false) => LongEnglish
        }
      }
    }
    Japanese | Symbol | Pending | Space if starts_in_letter => JapaneseLetter
    Japanese | Symbol | Pending | Space => Japanese
  }
}
