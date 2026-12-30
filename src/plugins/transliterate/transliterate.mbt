///|
fn read_kana(raw : String) -> String raise @engine.EngineError {
  let symbols = @plugins.preprocess([@symbols.SoundMark::{ }], raw)
  @romaji.to_kana(symbols.unwrap().to_array())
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
  match event.raw {
    Some(raw) => Some(Replace((event.reading)(raw)))
    None => None
  }
})

///|
/// 打鍵のまま
pub let as_typed : @plugins.KeyRule = KeyRule(event => {
  event.raw.map(raw => Replace(raw))
})
