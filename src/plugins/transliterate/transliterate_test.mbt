///|
/// `core` に届くキー
fn press(
  keyval : Int32,
  raw : String?,
  modifiers~ : Int32 = 0,
) -> @core.Key raise @engine.EngineError {
  let mut received : @core.Key = Other
  ignore(
    @plugins.Plugin::on_key(
      @transliterate.Transliterate::{ },
      {
        keyval,
        modifiers,
        key: Other,
        raw,
        selection: None,
        reading: raw => "<\{raw}>",
      },
      next=event => {
        received = event.key
        { state: Empty, handled: true, commit: None, error: None, }
      },
    ),
  )
  received
}

///|
test "F6〜F10 は未確定文字列を置き換える" {
  let raw = Some("va-gapakku,V")
  assert_eq(press(0xffc3, raw), Replace("ゔぁーがぱっく,V"))
  assert_eq(press(0xffc4, raw), Replace("ヴァーガパック,V"))
  assert_eq(press(0xffc5, raw), Replace("ｳﾞｧｰｶﾞﾊﾟｯｸ,V"))
  assert_eq(press(0xffc6, raw), Replace("<va-gapakku,V>"))
  assert_eq(press(0xffc7, raw), Replace("va-gapakku,V"))
  assert_eq(press(0xffc8, raw), Other)
}

///|
test "未確定文字列が無ければ、F6〜F10 をそのまま渡す" {
  assert_eq(press(0xffc4, None), Other)
}

///|
test "修飾キーと組み合わせた F6〜F10 は置き換えない" {
  // Shift, Control, Alt
  for modifiers in [1, 1 << 2, 1 << 3] {
    assert_eq(press(0xffc7, Some("ka"), modifiers~), Other)
  }
  // Caps Lock, Num Lock
  assert_eq(
    press(0xffc7, Some("ka"), modifiers=(1 << 1) | (1 << 4)),
    Replace("ka"),
  )
}
