///|
/// `core` に届く命令
fn press(
  bindings : Array[(@key.Press, @plugins.KeyRule)],
  key : @key.Key,
  modifiers : @key.Modifiers,
) -> @core.Command raise @engine.EngineError {
  let mut received : @core.Command = Exit
  ignore(
    @plugins.KeyMiddleware::on_key(
      @key_bindings.KeyBindings::new(
        bindings.map(b => (b.0, b.1 as &@plugins.KeyMiddleware)),
      ),
      {
        press: { key, modifiers, },
        command: Exit,
        left: "",
        right: "",
        raw: None,
        live: None,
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
test "キーと修飾キーが一致したときだけ置き換える" {
  let bindings = [
    (@key.Char('h').press(control=true), @key_bindings.delete_before_cursor),
    (@key.Char('[').press(control=true), @key_bindings.delete_before_cursor),
    (@key.Char('-').press(control=true), @key_bindings.commit),
    (@key.F(12).press(shift=true), @key_bindings.commit),
  ]
  let control = { ..@key.no_modifiers, control: true, }
  let shift = { ..@key.no_modifiers, shift: true, }
  assert_eq(press(bindings, Char('h'), control), DeleteBack)
  assert_eq(press(bindings, Char('['), control), DeleteBack)
  assert_eq(press(bindings, Char('-'), control), Commit)
  assert_eq(press(bindings, F(12), shift), Commit)
  // Caps Lock
  assert_eq(press(bindings, Char('H'), control), DeleteBack)
  assert_eq(press(bindings, Char('h'), @key.no_modifiers), Exit)
  assert_eq(press(bindings, Char('H'), { ..control, shift: true, }), Exit)
  // Alt
  assert_eq(press(bindings, Char('h'), { ..control, other: true, }), Exit)
  assert_eq(press(bindings, Char('a'), control), Exit)
}

///|
test "記号は、Shift が必要な配列でも一致する" {
  let bindings = [(@key.Char('?').press(control=true), @key_bindings.commit)]
  let control = { ..@key.no_modifiers, control: true, }
  assert_eq(press(bindings, Char('?'), { ..control, shift: true, }), Commit)
  assert_eq(press(bindings, Char('?'), control), Commit)
  assert_eq(
    press(bindings, Char('?'), { ..@key.no_modifiers, shift: true, }),
    Exit,
  )
}

///|
test "panic キーの重複" {
  ignore(
    @key_bindings.KeyBindings::new([
      (@key.Char('h').press(control=true), @key_bindings.commit),
      (@key.Char('h').press(control=true), @key_bindings.delete_before_cursor),
    ]),
  )
}
