///|
test "直前のかなを替える" {
  let modify = (raw : String?) => {
    let event : @plugins.KeyEvent = {
      press: { key: KanaModifier, modifiers: @key.no_modifiers, },
      command: Exit,
      left: "",
      right: "",
      raw,
      live: None,
      selection: None,
      reading: raw => raw,
    }
    let mut received : @core.Command = event.command
    ignore(
      @plugins.Plugin::on_key(@kana_modifier.modify, event, next=event => {
        received = event.command
        { state: Empty, handled: true, commit: None, error: None, }
      }),
    )
    received
  }
  for
    case in [
      ("はは", 'ば'),
      ("ば", 'ぱ'),
      ("ぱ", 'は'),
      ("つ", 'っ'),
      ("よ", 'ょ'),
      ("ん", 'ん'),
      ("ka", 'a'),
    ] {
    assert_eq(modify(Some(case.0)), ReplaceLast(case.1))
  }
  assert_eq(modify(None), ReplaceLast('゛'))
}

///|
test "直前のかなを半濁音にする" {
  let semivoice = (raw : String) => {
    let event : @plugins.KeyEvent = {
      press: { key: KanaSemivoiced, modifiers: @key.no_modifiers, },
      command: Exit,
      left: "",
      right: "",
      raw: Some(raw),
      live: None,
      selection: None,
      reading: raw => raw,
    }
    let mut received : @core.Command = event.command
    ignore(
      @plugins.Plugin::on_key(@kana_modifier.semivoice, event, next=event => {
        received = event.command
        { state: Empty, handled: true, commit: None, error: None, }
      }),
    )
    received
  }
  for
    case in [
      ("は", 'ぱ'),
      ("ば", 'ぱ'),
      ("ぱ", 'ぱ'),
      ("ほ", 'ぽ'),
      ("か", 'か'),
    ] {
    assert_eq(semivoice(case.0), ReplaceLast(case.1))
  }
}
