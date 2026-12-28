///|
/// `core` に届くキー
fn press(
  keyval : Int32,
  selection : @plugins.Selection?,
  modifiers~ : Int32 = 0,
) -> @core.Key raise @engine.EngineError {
  let mut received : @core.Key = Other
  ignore(
    @plugins.Plugin::on_key(
      @candidate_keys.CandidateKeys::{ },
      {
        keyval,
        modifiers,
        key: Other,
        raw: Some("ka"),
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
test "変換中の ↓ と ↑ は、次と前の候補を選ぶ" {
  assert_eq(press(0xff54, Some({ index: 0, count: 3, })), Select(1))
  assert_eq(press(0xff54, Some({ index: 2, count: 3, })), Select(0))
  assert_eq(press(0xff52, Some({ index: 0, count: 3, })), Select(2))
  assert_eq(press(0xff52, Some({ index: 2, count: 3, })), Select(1))
}

///|
test "候補が無いときと、修飾キーと組み合わせたときは、キーをそのまま渡す" {
  assert_eq(press(0xff54, None), Other)
  assert_eq(press(0xff54, Some({ index: 0, count: 3, }), modifiers=1), Other)
}
