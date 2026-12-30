///|
let event : @plugins.KeyEvent = {
  press: { key: Char('a'), modifiers: @key.no_modifiers, },
  command: Insert('a'),
  raw: None,
  live: None,
  left: "",
  right: "",
  selection: None,
  reading: raw => raw,
}

///|
/// 動作を実行し、`core` に届く命令と、アプリに渡さないかどうかを返す。
fn run(
  action : @key_bindings.Action,
  after~ : @core.State = Empty,
) -> (@core.Command, Bool) raise @engine.EngineError {
  let mut received = event.command
  let step = action(event, event => {
    received = event.command
    { state: after, handled: false, commit: None, error: None, }
  })
  (received, step.handled)
}

///|
/// 文字キーが、変換の対象として `core` に届くか
fn is_open(ime : @ime_switch.ImeSwitch) -> Bool raise @engine.EngineError {
  let (command, _) = run((event, next) => {
    @plugins.Plugin::on_key(ime, event, next~)
  })
  command == Insert('a')
}

///|
test "確定してから切り替える" {
  let ime = @ime_switch.ImeSwitch::new()
  assert_true(is_open(ime))
  assert_eq(run(ime.turn_off()), (Exit, true))
  assert_false(is_open(ime))
  assert_eq(run(ime.turn_on()), (Exit, true))
  assert_true(is_open(ime))
  assert_eq(run(ime.toggle()), (Exit, true))
  assert_false(is_open(ime))
  assert_eq(run(ime.toggle()), (Exit, true))
  assert_true(is_open(ime))
}

///|
test "leave は、キーをアプリに渡す" {
  let ime = @ime_switch.ImeSwitch::new()
  assert_eq(run(ime.leave()), (Exit, false))
  assert_false(is_open(ime))
}

///|
test "確定に失敗したら切り替えない" {
  let ime = @ime_switch.ImeSwitch::new()
  ignore(run(ime.turn_off(), after=Composing(raw="ka", live=None)))
  assert_true(is_open(ime))
}
