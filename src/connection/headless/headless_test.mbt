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
  {
    text: "<\{input.symbols}>",
    ends: Array::makei(length, i => i + 1),
    others: [],
    suggestions: [],
  }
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
fn press(id : String, c : Char) -> @connection.Incoming {
  Event(id, Key({ key: Char(c), modifiers: @key.no_modifiers, }))
}

///|
/// 指示の表示。`入力欄:未確定文字列`
fn sent(
  incoming : Array[@connection.Incoming],
  busy~ : Bool,
) -> Array[String] raise {
  let headless = @headless.Headless::new(incoming, busy~)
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
  let incoming = [press("a", 'k'), press("a", 'a')]
  assert_eq(sent(incoming, busy=false), ["a:k", "a:<k>", "a:<k>a", "a:<ka>"])
  assert_eq(sent(incoming, busy=true), ["a:k", "a:ka", "a:<ka>"])
}

///|
test "入力欄の破棄は、その入力欄のライブ変換だけをやめる" {
  let incoming = id => {
    [@connection.Opened("a"), Opened("b"), press("b", 'i'), Closed(id)]
  }
  assert_eq(sent(incoming("a"), busy=true), ["b:i", "b:<i>"])
  assert_eq(sent(incoming("b"), busy=true), ["b:i"])
}
