///|
/// `core` に届くキー
fn press(
  bindings : Array[(String, @key_bindings.Action)],
  keyval : Int32,
  modifiers : Int32,
  selection? : @plugins.Selection,
) -> @core.Key raise @engine.EngineError {
  let mut received : @core.Key = Other
  ignore(
    @plugins.Plugin::on_key(
      @key_bindings.KeyBindings::new(bindings),
      {
        keyval,
        modifiers,
        key: Other,
        raw: None,
        selection,
        reading: raw => raw,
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
test "キーと修飾キーが一致したときだけ置き換える" {
  let bindings = [
    ("C-h", @key_bindings.delete_before_cursor),
    ("C-[", @key_bindings.delete_before_cursor),
    ("C--", @key_bindings.commit),
    ("S-F12", @key_bindings.commit),
  ]
  let control = @plugins.CONTROL_MASK
  let shift = @plugins.SHIFT_MASK
  assert_eq(press(bindings, 'h'.to_int(), control), Backspace)
  assert_eq(press(bindings, '['.to_int(), control), Backspace)
  assert_eq(press(bindings, '-'.to_int(), control), Enter)
  assert_eq(press(bindings, 0xffc9, shift), Enter)
  // Caps Lock
  assert_eq(press(bindings, 'H'.to_int(), control | (1 << 1)), Backspace)
  assert_eq(press(bindings, 'h'.to_int(), 0), Other)
  assert_eq(press(bindings, 'H'.to_int(), control | shift), Other)
  // Alt
  assert_eq(press(bindings, 'h'.to_int(), control | (1 << 3)), Other)
  assert_eq(press(bindings, 'a'.to_int(), control), Other)
}

///|
test "記号は、Shift が必要な配列でも一致する" {
  let bindings = [("C-?", @key_bindings.commit)]
  let control = @plugins.CONTROL_MASK
  assert_eq(press(bindings, '?'.to_int(), control | @plugins.SHIFT_MASK), Enter)
  assert_eq(press(bindings, '?'.to_int(), control), Enter)
  assert_eq(press(bindings, '?'.to_int(), @plugins.SHIFT_MASK), Other)
}

///|
test "panic 解釈できない表記" {
  ignore(@key_bindings.KeyBindings::new([("A-h", @key_bindings.commit)]))
}

///|
test "panic 記号と S- の組み合わせ" {
  ignore(@key_bindings.KeyBindings::new([("S-1", @key_bindings.commit)]))
}

///|
test "panic キーの重複" {
  ignore(
    @key_bindings.KeyBindings::new([
      ("C-h", @key_bindings.commit),
      ("C-h", @key_bindings.delete_before_cursor),
    ]),
  )
}

///|
test "候補の選択は、端で反対側に回る。候補が無ければ、キーをそのまま渡す" {
  let bindings = [
    ("Down", @key_bindings.next_candidate),
    ("Up", @key_bindings.previous_candidate),
  ]
  let down = 0xff54
  let up = 0xff52
  assert_eq(
    press(bindings, down, 0, selection={ index: 0, count: 3, }),
    Select(1),
  )
  assert_eq(
    press(bindings, down, 0, selection={ index: 2, count: 3, }),
    Select(0),
  )
  assert_eq(
    press(bindings, up, 0, selection={ index: 0, count: 3, }),
    Select(2),
  )
  assert_eq(
    press(bindings, up, 0, selection={ index: 2, count: 3, }),
    Select(1),
  )
  assert_eq(press(bindings, down, 0), Other)
}
