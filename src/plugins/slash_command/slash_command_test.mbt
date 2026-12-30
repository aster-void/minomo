///|
/// 左文脈 `left` の後に `c` を打ったときの、`core` に渡るコマンド
fn press(left : String, c : Char, raw~ : String? = None) -> @core.Command raise {
  let event : @plugins.KeyEvent = {
    press: { key: Char(c), modifiers: @key.no_modifiers, },
    command: Insert(c),
    left,
    right: "",
    raw,
    live: None,
    selection: None,
    reading: raw => raw,
  }
  let mut received : @core.Command = Exit
  ignore(
    @plugins.Plugin::on_key(@slash_command.SlashCommand::{ }, event, next=event => {
      received = event.command
      { state: Empty, handled: true, commit: None, error: None, }
    }),
  )
  received
}

///|
test "行頭か空白の後の / は、アプリに渡す" {
  for left in ["", "\n", " ", "text ", "text\n"] {
    assert_eq(press(left, '/'), Exit)
  }
  assert_eq(press("text", '/'), Insert('/'))
  assert_eq(press("日本語", '/'), Insert('/'))
}

///|
test "/ で始まる語の続きの ASCII の文字は、アプリに渡す" {
  for left in ["/", "/commit", "text /a-b_c:d.e/f1"] {
    for c in ['a', 'Z', '0', '-', '_', ':', '/', '.'] {
      assert_eq(press(left, c), Exit)
    }
  }
}

///|
test "空白を打てば通常に戻り、対象外の文字は渡さない" {
  assert_eq(press("/commit ", 'a'), Insert('a'))
  assert_eq(press("a", 'b'), Insert('b'))
  assert_eq(press("/commit", '!'), Insert('!'))
  assert_eq(press("/commit", 'あ'), Insert('あ'))
  assert_eq(press("/commit", '日'), Insert('日'))
  assert_eq(press("/日本", 'a'), Insert('a'))
}

///|
test "未確定文字列があれば渡さない" {
  assert_eq(press("", '/', raw=Some("a")), Insert('/'))
  assert_eq(press("/a", 'b', raw=Some("a")), Insert('b'))
}
