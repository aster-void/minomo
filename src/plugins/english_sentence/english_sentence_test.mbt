///|
/// 左文脈 `left` の後に `raw` を打った状態で Space を押したときの、`core` に渡るコマンド
fn space(left : String, raw : String) -> @core.Command raise {
  let event : @plugins.KeyEvent = {
    press: { key: Space, modifiers: @key.no_modifiers, },
    command: Convert,
    left,
    right: "",
    raw: Some(raw),
    live: Some(() => {
      text: raw,
      reading: raw,
      ends: [],
      others: [],
      suggestions: [],
    }),
    selection: None,
    is_composing: true,
  }
  let mut received : @core.Command = Exit
  ignore(
    @plugins.Plugin::on_key(
      @english_sentence.insert_space(is_english=_ => false),
      event,
      next=event => {
        received = event.command
        { state: Empty, handled: true, commit: None, error: None, }
      },
    ),
  )
  received
}

///|
test "Markdown の行頭の記号の後の Space は、空白にする" {
  for raw in ["-", "*", "+", ">", "#", "######", "1.", "42."] {
    for left in ["", "\n", "text\n", "  ", "text\n\t  "] {
      assert_eq(space(left, raw), Insert(' '))
    }
  }
}

///|
test "行頭でなければ、記号の後の Space は変換" {
  for left in ["text", "text ", "- "] {
    assert_eq(space(left, "-"), Convert)
  }
  for raw in ["#######", "1", ".", "a.", "--", "-a"] {
    assert_eq(space("", raw), Convert)
  }
}
