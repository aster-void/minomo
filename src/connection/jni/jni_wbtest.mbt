///|
test "通知の JSON を読む" {
  let read = (text : String) => read_incoming(@json.parse(text))
  let key = (key : @key.Key) => {
    @connection.Incoming::Event(
      "1",
      Key({ key, modifiers: @key.no_modifiers, }),
    )
  }
  assert_eq(read("{\"id\":\"1\",\"key\":\"a\"}"), key(Char('a')))
  assert_eq(read("{\"id\":\"1\",\"key\":\" \"}"), key(Space))
  assert_eq(read("{\"id\":\"1\",\"key\":\"\\n\"}"), key(Enter))
  assert_eq(read("{\"id\":\"1\",\"key\":\"\\b\"}"), key(Backspace))
  assert_eq(
    read("{\"id\":\"1\",\"left\":\"左\",\"right\":\"右\"}"),
    Event("1", Surrounding(left="左", right="右")),
  )
  assert_eq(read("{\"id\":\"1\",\"secret\":true}"), Event("1", Secret(true)))
  assert_eq(read("{\"id\":\"1\",\"key\":\"\\u001c\"}"), key(Unknown))
  assert_eq(read("{\"id\":\"1\",\"key\":\"\\u001e\"}"), key(KanaModifier))
  assert_eq(read("{\"id\":\"1\",\"key\":\"\\u001f\"}"), key(KanaSemivoiced))
  assert_eq(
    read("{\"id\":\"1\",\"accept\":\"字\"}"),
    Event("1", Command(Accept("字"))),
  )
  assert_eq(
    read("{\"id\":\"1\",\"convert\":true}"),
    Event("1", Command(Convert)),
  )
  assert_eq(read("{\"id\":\"1\",\"cancel\":true}"), Event("1", Command(Cancel)))
  assert_eq(read("{\"id\":\"1\",\"closed\":true}"), Closed("1"))
  let invalid = try read("{\"id\":\"1\",\"key\":\"ab\"}") catch {
    _ => true
  } noraise {
    _ => false
  }
  assert_true(invalid)
}

///|
test "指示を JSON で書く" {
  let candidates : @engine.Candidates = {
    first: { text: "∞", description: Some("無限大"), },
    rest: [@engine.Candidate::plain("無限")],
  }
  assert_eq(
    write_effects([
      Commit("\"字\""),
      Preedit(Some({ text: "あ", converted: false, })),
      Preedit(None),
      Candidates(Some({ candidates, index: Some(1), })),
      Candidates(None),
      Message(Some("理由")),
      PassKey,
    ]).stringify(),
    "[{\"commit\":\"\\\"字\\\"\"},{\"preedit\":\"あ\",\"converted\":false},{\"preedit\":null},{\"candidates\":[{\"text\":\"∞\",\"description\":\"無限大\"},{\"text\":\"無限\",\"description\":null}],\"index\":1},{\"candidates\":null},{\"message\":\"理由\"},{\"passKey\":true}]",
  )
}
