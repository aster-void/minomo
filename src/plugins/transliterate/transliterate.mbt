///|
fn read_kana(raw : String) -> String raise @engine.EngineError {
  let symbols = @plugins.preprocess([@symbols.sound_mark], raw)
  @romaji.to_kana(symbols.to_array())
}

///|
/// 打鍵をそのままローマ字として読んだかなに置き換える。
pub let hiragana : @plugins.KeyRule = KeyRule(event => {
  event.raw.map(raw => Replace(read_kana(raw)))
})

///|
pub let katakana : @plugins.KeyRule = KeyRule(event => {
  event.raw.map(raw => Replace(@romaji.to_katakana(read_kana(raw))))
})

///|
pub let half_width_katakana : @plugins.KeyRule = KeyRule(event => {
  event.raw.map(raw => {
    Replace(to_half_width(@romaji.to_katakana(read_kana(raw))))
  })
})

///|
/// 英単語を残したかな。英単語の区別はエンジンが行う。
pub let reading : @plugins.KeyRule = KeyRule(event => {
  guard event.live is Some(live) else { return None }
  Some(Replace(live().reading))
})

///|
/// 打鍵のまま
pub let as_typed : @plugins.KeyRule = KeyRule(event => {
  event.raw.map(raw => Replace(raw))
})
