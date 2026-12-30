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
/// OS を使わない接続。渡した通知を順に送り、指示を `sent` に記録する。
priv struct Headless {
  incoming : Array[@connection.Incoming]
  mut at : Int32
  /// 連続した通知の途中とみなす (`has_pending`) か。false なら、通知のたびにライブ変換する
  busy : Bool
  sent : Array[(@connection.ContextId, Array[@session.Effect])]
}

///|
impl @connection.Connection for Headless with fn receive(self) {
  guard self.incoming.get(self.at) is Some(incoming) else {
    return Disconnected
  }
  self.at += 1
  incoming
}

///|
impl @connection.Connection for Headless with fn send(self, id, effects) {
  self.sent.push((id, effects))
}

///|
impl @connection.Connection for Headless with fn has_pending(self) {
  self.busy && self.at < self.incoming.length()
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
  let headless = Headless::{ incoming, at: 0, busy, sent: [], }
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
