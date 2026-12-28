///|
/// 動作を実行したときに `core` に届くキー
fn run(
  action : @key_bindings.Action,
  raw : String?,
) -> @core.Key raise @engine.EngineError {
  let mut received : @core.Key = Other
  ignore(
    action(
      {
        keyval: 0,
        modifiers: 0,
        key: Other,
        raw,
        selection: None,
        reading: raw => "<\{raw}>",
      },
      event => {
        received = event.key
        { state: Empty, handled: true, commit: None, error: None, }
      },
    ),
  )
  received
}

///|
test "未確定文字列を置き換える" {
  let raw = Some("va-gapakku,V")
  for
    case in [
      (@transliterate.hiragana, "ゔぁーがぱっく,V"),
      (@transliterate.katakana, "ヴァーガパック,V"),
      (@transliterate.half_width_katakana, "ｳﾞｧｰｶﾞﾊﾟｯｸ,V"),
      (@transliterate.reading, "<va-gapakku,V>"),
      (@transliterate.as_typed, "va-gapakku,V"),
    ] {
    assert_eq(run(case.0, raw), Replace(case.1))
  }
}

///|
test "未確定文字列が無ければ、キーをそのまま渡す" {
  assert_eq(run(@transliterate.katakana, None), Other)
  assert_eq(run(@transliterate.reading, None), Other)
}
