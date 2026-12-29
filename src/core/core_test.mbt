///|
/// 呼び出しを記録し、`<symbols>` を返すエンジン。`broken` の間は全メソッドが失敗する。
priv struct Fake {
  calls : Array[String]
  mut broken : Bool
}

///|
fn Fake::call(self : Fake, name : String) -> Unit raise @engine.EngineError {
  if self.broken {
    raise EngineError("broken")
  }
  self.calls.push(name)
}

///|
impl @engine.Engine for Fake with fn reading(_, input) {
  input.symbols
}

///|
impl @engine.Engine for Fake with fn live(self, input) {
  self.call("live \{input.left}|\{input.symbols}")
  let length = input.symbols.length()
  // 2 文字ずつ区切る
  let ends = Array::makei((length + 1) / 2, i => Int32::min((i + 1) * 2, length))
  { text: "<\{input.symbols}>", ends, }
}

///|
impl @engine.Engine for Fake with fn convert(self, input) {
  self.call("convert \{input.left}|\{input.symbols}")
  @engine.Candidates::plain("1\{input.symbols}", ["2\{input.symbols}"])
}

///|
impl @engine.Engine for Fake with fn accepted(self, input, output) {
  self.call("accepted \{input.left}|\{input.symbols}|\{output}")
}

///|
priv struct Session {
  engine : Fake
  mut state : @core.State
  committed : StringBuilder
}

///|
fn Session::new() -> Session {
  {
    engine: { calls: [], broken: false, },
    state: Empty,
    committed: StringBuilder(),
  }
}

///|
fn Session::press(self : Session, key : @core.Key) -> @core.Step {
  let step = @core.handle(self.state, self.engine, "L", key)
  self.state = step.state
  if step.commit is Some(text) {
    self.committed.write_string(text)
  }
  step
}

///|
fn Session::type_(self : Session, text : String) -> Unit {
  for c in text {
    ignore(self.press(Char(c)))
  }
}

///|
fn Session::idle(self : Session) -> Unit raise @engine.EngineError {
  self.state = @core.idle(self.state, self.engine, "L")
}

///|
test "追いついていない打鍵は、変換済みの文字列の後ろに表示する" {
  let s = Session::new()
  s.type_("ka")
  assert_eq(@core.view(s.state), Composing("ka"))
  s.idle()
  s.type_("ki")
  assert_eq(@core.view(s.state), Composing("<ka>ki"))
  s.idle()
  assert_eq(@core.view(s.state), Composing("<kaki>"))
  assert_eq(s.engine.calls, ["live L|ka", "live L|kaki"])
}

///|
test "Enter は、変換が古いときだけ変換し直して確定する" {
  let s = Session::new()
  s.type_("ka")
  s.idle()
  ignore(s.press(Enter))
  s.type_("ki")
  ignore(s.press(Enter))
  assert_eq(s.committed.to_string(), "<ka><ki>")
  assert_eq(s.state, Empty)
  assert_eq(s.engine.calls, [
    "live L|ka", "accepted L|ka|<ka>", "live L|ki", "accepted L|ki|<ki>",
  ])
}

///|
test "Space は候補を循環し、次の文字で確定して入力を続ける" {
  let s = Session::new()
  s.type_("ka")
  ignore(s.press(Space))
  guard @core.view(s.state) is Converted(_, index=0) else { fail("1 件目") }
  ignore(s.press(Space))
  guard @core.view(s.state) is Converted(_, index=1) else { fail("2 件目") }
  ignore(s.press(Space))
  ignore(s.press(Space))
  ignore(s.press(Space))
  s.type_("k")
  assert_eq(s.committed.to_string(), "2ka")
  assert_eq(s.state, Composing(raw="k", live=None))
}

///|
test "変換の取り消しと打鍵の削除" {
  let s = Session::new()
  s.type_("ka")
  ignore(s.press(Space))
  ignore(s.press(Backspace))
  assert_eq(s.state, Composing(raw="ka", live=None))
  ignore(s.press(Backspace))
  ignore(s.press(Backspace))
  assert_eq(s.state, Empty)
  assert_false(s.press(Backspace).handled)
  s.type_("ka")
  ignore(s.press(Escape))
  assert_eq(s.state, Empty)
  assert_eq(s.committed.to_string(), "")
}

///|
test "Backspace は、エンジンが返した区切りまで削除する。続けて削除する間は変換し直さない" {
  let s = Session::new()
  s.type_("kakik")
  s.idle()
  ignore(s.press(Backspace))
  assert_eq(s.state.raw(), Some("kaki"))
  ignore(s.press(Backspace))
  assert_eq(s.state.raw(), Some("ka"))
  assert_eq(s.engine.calls, ["live L|kakik"])
  // 追いついていない打鍵があれば、変換してから削除する
  s.type_("ku")
  ignore(s.press(Backspace))
  assert_eq(s.state.raw(), Some("ka"))
  assert_eq(s.engine.calls, ["live L|kakik", "live L|kaku"])
  // 変換できなければ、打鍵を 1 つ削除する
  s.engine.broken = true
  s.type_("ke")
  ignore(s.press(Backspace))
  assert_eq(s.state.raw(), Some("kak"))
}

///|
test "Select は変換中の候補を選ぶ" {
  let s = Session::new()
  assert_false(s.press(Select(0)).handled)
  s.type_("ka")
  ignore(s.press(Select(1)))
  assert_eq(s.state, Composing(raw="ka", live=None))
  ignore(s.press(Space))
  // 候補は 1ka・2ka・ka
  for case in [(2, 2), (3, 2), (-1, 2), (1, 1)] {
    ignore(s.press(Select(case.0)))
    guard @core.view(s.state) is Converted(_, index~) else { fail("変換中") }
    assert_eq(index, case.1)
  }
  ignore(s.press(Enter))
  assert_eq(s.committed.to_string(), "2ka")
}

///|
test "Replace は表示を置き換え、確定・変換・取り消しができる" {
  let s = Session::new()
  assert_false(s.press(Replace("カ")).handled)
  s.type_("ka")
  ignore(s.press(Replace("カ")))
  assert_eq(
    @core.view(s.state),
    Converted(@engine.Candidates::plain("カ", []), index=0),
  )
  ignore(s.press(Replace("ｶ")))
  s.type_("k")
  assert_eq(s.committed.to_string(), "ｶ")
  assert_eq(s.engine.calls, ["accepted L|ka|ｶ"])
  ignore(s.press(Replace("ｋ")))
  ignore(s.press(Backspace))
  assert_eq(s.state, Composing(raw="k", live=None))
  ignore(s.press(Replace("ｋ")))
  ignore(s.press(Space))
  assert_true(s.state is Converted(_, _, index=0))
}

///|
test "解釈しないキーは、確定してからアプリに渡す" {
  let s = Session::new()
  assert_false(s.press(Space).handled)
  s.type_("ka")
  let step = s.press(Other)
  assert_false(step.handled)
  assert_eq(step.commit, Some("<ka>"))
}

///|
test "エンジンが失敗しても打鍵を失わない" {
  let s = Session::new()
  s.type_("ka")
  let composing = s.state
  s.engine.broken = true
  for key in ([Space, Enter, Other] : Array[@core.Key]) {
    let step = s.press(key)
    assert_true(step.handled)
    assert_true(step.error is Some(_))
    assert_eq(s.state, composing)
  }
  s.engine.broken = false
  ignore(s.press(Space))
  s.engine.broken = true
  // accepted の失敗は、確定を取り消さない
  let step = s.press(Enter)
  assert_eq(step.commit, Some("1ka"))
  assert_true(step.error is Some(_))
}

///|
test "最後の候補は打鍵のままにし、Backspace は入力中に戻る" {
  let s = Session::new()
  s.type_("a->b")
  ignore(s.press(Space))
  assert_eq(s.engine.calls, ["convert L|a->b"])
  guard @core.view(s.state) is Converted(candidates, ..) else {
    fail("変換中")
  }
  assert_eq(candidates, @engine.Candidates::plain("1a->b", ["2a->b", "a->b"]))
  ignore(s.press(Backspace))
  assert_eq(s.state, Composing(raw="a->b", live=None))
}
