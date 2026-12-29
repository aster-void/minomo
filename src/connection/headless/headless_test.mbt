///|
/// `<打鍵>` に変換するエンジン
priv struct Fake {}

///|
impl @engine.Engine for Fake with fn reading(_, input) {
  input.symbols
}

///|
impl @engine.Engine for Fake with fn live(_, input) {
  let length = input.symbols.length()
  { text: "<\{input.symbols}>", ends: Array::makei(length, i => i + 1), }
}

///|
impl @engine.Engine for Fake with fn convert(_, input) {
  @engine.Candidates::plain(input.symbols, [])
}

///|
impl @engine.Engine for Fake with fn accepted(_, _, _) {
  ()
}

///|
/// `a` の入力欄で「ka」と打ってから、`b` の入力欄で「i」と打ったときの、指示の表示
fn sent(busy~ : Bool) -> Array[String] raise {
  let press = (id, c) => {
    @connection.Event(id, Key({ key: Char(c), modifiers: @key.no_modifiers, }))
  }
  let headless = @headless.Headless::new(
    [
      Opened("a"),
      Opened("b"),
      press("a", 'k'),
      press("a", 'a'),
      press("b", 'i'),
      Closed("a"),
    ],
    busy~,
  )
  @connection.run(headless, open=() => @session.Session::new(Fake::{ }, []))
  headless.sent.map(sent => {
    let texts = sent.1.map(effect => {
      match effect {
        Preedit(Some({ text, .. })) => text
        _ => "?"
      }
    })
    "\{sent.0}:\{texts.join(",")}"
  })
}

///|
test "未処理の通知が無いときに、ライブ変換する" {
  assert_eq(sent(busy=false), [
    "a:k", "a:<k>", "a:<k>a", "a:<ka>", "b:i", "b:<i>",
  ])
  assert_eq(sent(busy=true), ["a:k", "a:ka", "b:i", "b:<i>"])
}
