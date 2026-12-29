///|
/// 打鍵をそのままローマ字として読んだかなに置き換える。
pub let hiragana : @key_bindings.Action = @key_bindings.replace_command(event => {
  event.raw.map(raw => Replace(@romaji.to_kana(raw.to_array())))
})

///|
pub let katakana : @key_bindings.Action = @key_bindings.replace_command(event => {
  event.raw.map(raw => {
    Replace(@romaji.to_katakana(@romaji.to_kana(raw.to_array())))
  })
})

///|
pub let half_width_katakana : @key_bindings.Action = @key_bindings.replace_command(event => {
    event.raw.map(raw => {
      Replace(
        to_half_width(@romaji.to_katakana(@romaji.to_kana(raw.to_array()))),
      )
    })
  },
)

///|
/// 英単語を残したかな。英単語の区別はエンジンが行う。
pub let reading : @key_bindings.Action = @key_bindings.replace_command(event => {
  match event.raw {
    Some(raw) => Some(Replace((event.reading)(raw)))
    None => None
  }
})

///|
/// 打鍵のまま
pub let as_typed : @key_bindings.Action = @key_bindings.replace_command(event => {
  event.raw.map(raw => Replace(raw))
})
