///|
/// `ImeSwitch` を通した後に `core` へ届くキーと、アプリに渡さないかどうかを返す。
fn press(
  ime : @ime_switch.ImeSwitch,
  keyval : Int32,
  key : @core.Key,
  after~ : @core.State = Empty,
) -> (@core.Key, Bool) raise @engine.EngineError {
  let mut received = key
  let step = @plugins.Plugin::on_key(
    ime,
    {
      keyval,
      modifiers: 0,
      key,
      raw: None,
      selection: None,
      reading: raw => raw,
    },
    next=event => {
      received = event.key
      { state: after, handled: false, commit: None, error: None, }
    },
  )
  (received, step.handled)
}

///|
test "無変換から変換までの間は、キーをアプリに渡す" {
  let ime = @ime_switch.ImeSwitch::new()
  assert_eq(press(ime, 0x61, Char('a')), (Char('a'), false))
  assert_eq(press(ime, 0xff22, Other), (Other, true))
  assert_eq(press(ime, 0x61, Char('a')), (Other, false))
  assert_eq(press(ime, 0xff23, Other), (Other, true))
  assert_eq(press(ime, 0x61, Char('a')), (Char('a'), false))
}

///|
test "確定に失敗したら切り替えない" {
  let ime = @ime_switch.ImeSwitch::new()
  ignore(press(ime, 0xff22, Other, after=Composing(raw="ka", live=None)))
  assert_eq(press(ime, 0x61, Char('a')), (Char('a'), false))
}

///|
test "Esc は確定してからアプリに渡し、変換なしにする" {
  let ime = @ime_switch.ImeSwitch::new()
  assert_eq(press(ime, 0xff1b, Escape), (Other, false))
  assert_eq(press(ime, 0x61, Char('a')), (Other, false))
}
