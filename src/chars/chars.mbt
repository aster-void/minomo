///|
/// ASCII の英字か。列の範囲の外 (None) は英字ではない。
pub fn is_letter(c : Char?) -> Bool {
  c is Some('a'..<='z' | 'A'..<='Z')
}

///|
/// ASCII の英数字
pub fn is_word(c : Char) -> Bool {
  c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9')
}

///|
/// カタカナと長音
pub fn is_katakana(c : Char) -> Bool {
  c is ('ァ'..<='ヺ' | 'ー')
}

///|
/// ひらがな・カタカナと長音
pub fn is_kana(c : Char) -> Bool {
  c is ('ぁ'..<='ゖ') || is_katakana(c)
}

///|
pub fn is_kanji(c : Char) -> Bool {
  c is ('々' | '\u{3400}'..<='\u{4DBF}' | '\u{4E00}'..<='\u{9FFF}')
}

///|
/// かな・漢字。約物は含まない。
pub fn is_japanese(c : Char) -> Bool {
  is_kana(c) || is_kanji(c)
}
