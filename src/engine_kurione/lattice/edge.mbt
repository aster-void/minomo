///|
pub(all) enum Kind {
  Japanese
  English
  /// 辞書に無い大文字・数字・記号と、拡張子
  Symbol
  /// 末尾の、打ちかけのローマ字
  Pending
  /// ほかに解釈が無い、小文字 1 文字
  Letter
  /// 打鍵の空白
  Space
}

///|
/// 打鍵の直し方
#derive(Eq, Hash)
pub(all) enum Correction {
  /// 打鍵のとおり
  Typed
  /// 濁点・半濁点・小書きの付け忘れを補った
  Modified
  /// 打ち間違いを 1 か所直した
  Corrected
}

///|
/// 記号列の途中から `end` までの語
pub(all) struct Edge {
  end : Int32
  token : @dictionary.Token
  /// 日本語の語はかな、英単語は `token.surface` と同じ表記
  reading : String
  kind : Kind
  correction : Correction
  /// 語の中を、かな 1 つか英字 1 文字に区切る位置。最後は `end`
  ends : Array[Int32]
}

///|
pub fn text(words : ArrayView[Edge]) -> String {
  words.iter().map(word => word.token.surface).join("")
}

///|
pub fn is_letter(c : Char?) -> Bool {
  c is Some('a'..<='z' | 'A'..<='Z')
}

///|
pub fn english(
  at : Int32,
  end : Int32,
  surface : String,
  part : @dictionary.PartOfSpeech,
  cost : Int32,
) -> Edge {
  {
    end,
    token: { left: part, right: part, cost, surface, },
    reading: surface,
    kind: English,
    correction: Typed,
    ends: Array::makei(end - at, i => at + i + 1),
  }
}

///|
/// 一覧に無い、大文字で始まる綴りと変数名など (`foo_bar`・`camelCase`) のコスト。一覧の語より高くし、短い綴りの後に日本語が続く読みと比べられるように長さに比例させる。
pub const CAPITALIZED_COST : Int32 = 4000

///|
const CAPITALIZED_LETTER_COST : Int32 = 900

///|
/// 一覧に無い英単語とみなした、`at` から `end` までの打鍵
pub fn literal(
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  at : Int32,
  end : Int32,
) -> Edge {
  english(
    at,
    end,
    String::from_array(symbols[at:end]),
    dictionary.unlisted().noun,
    CAPITALIZED_COST + CAPITALIZED_LETTER_COST * (end - at),
  )
}
