///|
/// 修飾キーなしの F6〜F10 で、未確定文字列をかな・カタカナ・半角カタカナ・英単語を残したかな・打鍵のままに置き換える。
/// F6〜F8 のかなは、打鍵をそのままローマ字として読んだもの。F9 のかなは、エンジンの読み。
pub(all) struct Transliterate {}

///|
pub impl @plugins.Plugin for Transliterate with fn on_key(_, event, next~) {
  guard event.raw is Some(raw) &&
    (event.modifiers & (@plugins.SHIFT_MASK | @plugins.SHORTCUT_MASK)) == 0 else {
    return next(event)
  }
  let kana = () => @romaji.to_kana(raw.to_array())
  let text = match event.keyval {
    // F6
    0xffc3 => kana()
    // F7
    0xffc4 => katakana(kana())
    // F8
    0xffc5 => half_katakana(katakana(kana()))
    // F9
    0xffc6 => (event.reading)(raw)
    // F10
    0xffc7 => raw
    _ => return next(event)
  }
  next({ ..event, key: Replace(text), })
}
