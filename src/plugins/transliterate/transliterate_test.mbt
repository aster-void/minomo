///|
fn event(raw : String?) -> @plugins.KeyEvent {
  {
    keyval: 0,
    modifiers: 0,
    key: Other,
    raw,
    selection: None,
    reading: raw => "<\{raw}>",
  }
}

///|
test "未確定文字列を置き換える" {
  let event = event(Some("va-gapakku,V"))
  assert_eq(
    @transliterate.hiragana(event),
    Some(Replace("ゔぁーがぱっく,V")),
  )
  assert_eq(
    @transliterate.katakana(event),
    Some(Replace("ヴァーガパック,V")),
  )
  assert_eq(
    @transliterate.half_width_katakana(event),
    Some(Replace("ｳﾞｧｰｶﾞﾊﾟｯｸ,V")),
  )
  assert_eq(@transliterate.reading(event), Some(Replace("<va-gapakku,V>")))
  assert_eq(@transliterate.as_typed(event), Some(Replace("va-gapakku,V")))
}

///|
test "未確定文字列が無ければ何もしない" {
  assert_eq(@transliterate.katakana(event(None)), None)
  assert_eq(@transliterate.reading(event(None)), None)
}
