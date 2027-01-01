///|
/// 動作を実行したときに `core` に届く命令
fn run(
  action : @plugins.KeyRule,
  raw : String?,
) -> @core.Command raise @engine.EngineError {
  let mut received : @core.Command = Exit
  ignore(
    @plugins.Plugin::on_key(
      action,
      {
        press: { key: Unknown, modifiers: @key.no_modifiers, },
        command: Exit,
        raw,
        live: raw.map(raw => {
          () => {
            text: raw,
            reading: "<\{raw}>",
            ends: [],
            others: [],
            suggestions: [],
          }
        }),
        left: "",
        right: "",
        selection: None,
        is_composing: false,
      },
      next=event => {
        received = event.command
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
test "かな入力の濁点・半濁点は、直前のかなとまとめる" {
  let raw = Some("か゛っは゜")
  for
    case in [
      (@transliterate.hiragana, "がっぱ"),
      (@transliterate.katakana, "ガッパ"),
      (@transliterate.half_width_katakana, "ｶﾞｯﾊﾟ"),
      (@transliterate.as_typed, "か゛っは゜"),
    ] {
    assert_eq(run(case.0, raw), Replace(case.1))
  }
}

///|
test "未確定文字列が無ければ、命令を変えずに渡す" {
  assert_eq(run(@transliterate.katakana, None), Exit)
  assert_eq(run(@transliterate.reading, None), Exit)
}
