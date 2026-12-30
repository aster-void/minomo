///|
/// 呼び出しを記録し、`<symbols>` を返すエンジン。`\` を含む打鍵には、予測を 2 つ返す。`broken` の間は全メソッドが失敗する。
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
  let suggestions = if input.symbols.contains("\\") {
    [@engine.Candidate::plain("s1"), @engine.Candidate::plain("s2")]
  } else {
    []
  }
  let others = [@engine.Candidate::plain("他\{input.symbols}")]
  { text: "<\{input.symbols}>", ends, others, suggestions, }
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
fn Session::press(self : Session, command : @core.Command) -> @core.Step {
  let step = @core.handle(self.state, self.engine, "L", command)
  self.state = step.state
  if step.commit is Some(text) {
    self.committed.write_string(text)
  }
  step
}

///|
fn Session::type_(self : Session, text : String) -> Unit {
  for c in text {
    ignore(self.press(Insert(c)))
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
  assert_eq(
    @core.view(s.state),
    Composing("ka", candidates=None, suggestions=[]),
  )
  s.idle()
  s.type_("ki")
  assert_eq(
    @core.view(s.state),
    Composing("<ka>ki", candidates=None, suggestions=[]),
  )
  s.idle()
  assert_eq(
    @core.view(s.state),
    Composing(
      "<kaki>",
      candidates=Some(@engine.Candidates::plain("<kaki>", ["他kaki", "kaki"])),
      suggestions=[],
    ),
  )
  assert_eq(s.engine.calls, ["live L|ka", "live L|kaki"])
}

///|
test "Commit は、変換が古いときだけ変換し直して確定する" {
  let s = Session::new()
  s.type_("ka")
  s.idle()
  ignore(s.press(Commit))
  s.type_("ki")
  ignore(s.press(Commit))
  assert_eq(s.committed.to_string(), "<ka><ki>")
  assert_eq(s.state, Empty)
  assert_eq(s.engine.calls, [
    "live L|ka", "accepted L|ka|<ka>", "live L|ki", "accepted L|ki|<ki>",
  ])
}

///|
test "Convert は候補を循環し、次の文字で確定して入力を続ける" {
  let s = Session::new()
  s.type_("ka")
  ignore(s.press(Convert))
  guard @core.view(s.state) is Converted(_, index=0) else { fail("1 件目") }
  ignore(s.press(Convert))
  guard @core.view(s.state) is Converted(_, index=1) else { fail("2 件目") }
  ignore(s.press(Convert))
  ignore(s.press(Convert))
  ignore(s.press(Convert))
  s.type_("k")
  assert_eq(s.committed.to_string(), "2ka")
  assert_eq(s.state, Composing(raw="k", live=None))
}

///|
test "Convert は打鍵の末尾の空白 1 つを除く" {
  for case in [("ka ", "ka"), ("ka  ", "ka "), (" ", " ")] {
    let s = Session::new()
    s.type_(case.0)
    ignore(s.press(Convert))
    assert_eq(s.state.raw(), Some(case.1))
    assert_eq(s.engine.calls, ["convert L|\{case.1}"])
  }
}

///|
test "live は、表示が最新ならエンジンを呼ばない" {
  let s = Session::new()
  let live = () => @core.live(s.state, s.engine, "L").map(live => live())
  assert_eq(live(), None)
  s.type_("ka")
  s.idle()
  assert_eq(live(), Some("<ka>"))
  assert_eq(s.engine.calls, ["live L|ka"])
  s.type_("k")
  assert_eq(live(), Some("<kak>"))
  assert_eq(s.engine.calls, ["live L|ka", "live L|kak"])
  ignore(s.press(Convert))
  assert_eq(live(), None)
}

///|
test "変換の取り消しと打鍵の削除" {
  let s = Session::new()
  s.type_("ka")
  ignore(s.press(Convert))
  ignore(s.press(DeleteBack))
  assert_eq(s.state, Composing(raw="ka", live=None))
  ignore(s.press(DeleteBack))
  ignore(s.press(DeleteBack))
  assert_eq(s.state, Empty)
  assert_false(s.press(DeleteBack).handled)
  s.type_("ka")
  ignore(s.press(Cancel))
  assert_eq(s.state, Empty)
  assert_eq(s.committed.to_string(), "")
}

///|
test "DeleteBack は、エンジンが返した区切りまで削除する。続けて削除する間は変換し直さない" {
  let s = Session::new()
  s.type_("kakik")
  s.idle()
  ignore(s.press(DeleteBack))
  assert_eq(s.state.raw(), Some("kaki"))
  ignore(s.press(DeleteBack))
  assert_eq(s.state.raw(), Some("ka"))
  assert_eq(s.engine.calls, ["live L|kakik"])
  // 追いついていない打鍵があれば、変換してから削除する
  s.type_("ku")
  ignore(s.press(DeleteBack))
  assert_eq(s.state.raw(), Some("ka"))
  assert_eq(s.engine.calls, ["live L|kakik", "live L|kaku"])
  // 変換できなければ、打鍵を 1 つ削除する
  s.engine.broken = true
  s.type_("ke")
  ignore(s.press(DeleteBack))
  assert_eq(s.state.raw(), Some("kak"))
}

///|
test "Select は変換中の候補を選ぶ" {
  let s = Session::new()
  assert_false(s.press(Select(0)).handled)
  s.type_("ka")
  ignore(s.press(Select(1)))
  assert_eq(s.state, Composing(raw="ka", live=None))
  ignore(s.press(Convert))
  // 候補は 1ka・2ka・ka
  for case in [(2, 2), (3, 2), (-1, 2), (1, 1)] {
    ignore(s.press(Select(case.0)))
    guard @core.view(s.state) is Converted(_, index~) else { fail("変換中") }
    assert_eq(index, case.1)
  }
  ignore(s.press(Commit))
  assert_eq(s.committed.to_string(), "2ka")
}

///|
test "予測は、選ぶまで確定に影響しない。選ぶと変換中になる" {
  let s = Session::new()
  s.type_("\\a")
  s.idle()
  let suggestions = ["s1", "s2"].map(@engine.Candidate::plain)
  assert_eq(
    @core.view(s.state),
    Composing(
      "<\\a>",
      candidates=Some(@engine.Candidates::plain("<\\a>", ["他\\a", "\\a"])),
      suggestions~,
    ),
  )
  // ライブ変換が追いついていない
  s.type_("b")
  assert_eq(
    @core.view(s.state),
    Composing("<\\a>b", candidates=None, suggestions=[]),
  )
  ignore(s.press(Select(0)))
  assert_eq(s.state.raw(), Some("\\ab"))
  assert_false(s.state is Converted(_))
  s.idle()
  ignore(s.press(Select(2)))
  assert_false(s.state is Converted(_))
  ignore(s.press(Select(1)))
  assert_eq(
    @core.view(s.state),
    Converted(@engine.Candidates::plain("s1", ["s2", "\\ab"]), index=1),
  )
  ignore(s.press(Commit))
  assert_eq(s.engine.calls, ["live L|\\a", "live L|\\ab", "accepted L|\\ab|s2"])
  s.type_("\\a")
  s.idle()
  ignore(s.press(Commit))
  assert_eq(s.committed.to_string(), "s2<\\a>")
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
  ignore(s.press(DeleteBack))
  assert_eq(s.state, Composing(raw="k", live=None))
  ignore(s.press(Replace("ｋ")))
  ignore(s.press(Convert))
  assert_true(s.state is Converted(_, _, index=0))
}

///|
test "Exit は、確定してからキーをアプリに渡す" {
  let s = Session::new()
  assert_false(s.press(Convert).handled)
  s.type_("ka")
  let step = s.press(Exit)
  assert_false(step.handled)
  assert_eq(step.commit, Some("<ka>"))
}

///|
test "エンジンが失敗しても打鍵を失わない" {
  let s = Session::new()
  s.type_("ka")
  let composing = s.state
  s.engine.broken = true
  for command in ([Convert, Commit, Exit] : Array[@core.Command]) {
    let step = s.press(command)
    assert_true(step.handled)
    assert_true(step.error is Some(_))
    assert_eq(s.state, composing)
  }
  s.engine.broken = false
  ignore(s.press(Convert))
  s.engine.broken = true
  // accepted の失敗は、確定を取り消さない
  let step = s.press(Commit)
  assert_eq(step.commit, Some("1ka"))
  assert_true(step.error is Some(_))
}

///|
test "最後の候補は打鍵のままにし、DeleteBack は入力中に戻る" {
  let s = Session::new()
  s.type_("a->b")
  ignore(s.press(Convert))
  assert_eq(s.engine.calls, ["convert L|a->b"])
  guard @core.view(s.state) is Converted(candidates, ..) else {
    fail("変換中")
  }
  assert_eq(candidates, @engine.Candidates::plain("1a->b", ["2a->b", "a->b"]))
  ignore(s.press(DeleteBack))
  assert_eq(s.state, Composing(raw="a->b", live=None))
}

///|
test "Accept は、表示している候補か予測を確定する" {
  let s = Session::new()
  assert_false(s.press(Accept("ka")).handled)
  s.type_("ka")
  s.idle()
  // ライブ変換が追いついていない打鍵を失わない
  s.type_("k")
  ignore(s.press(Accept("他ka")))
  assert_eq(s.state.raw(), Some("kak"))
  s.idle()
  ignore(s.press(Accept("他ka")))
  assert_eq(s.state.raw(), Some("kak"))
  ignore(s.press(Accept("他kak")))
  assert_eq(s.state, Empty)
  s.type_("\\a")
  s.idle()
  ignore(s.press(Accept("s2")))
  s.type_("ka")
  ignore(s.press(Convert))
  ignore(s.press(Accept("他ka")))
  assert_true(s.state is Converted(_))
  ignore(s.press(Accept("2ka")))
  assert_eq(s.committed.to_string(), "他kaks22ka")
  assert_eq(s.engine.calls.filter(c => c.has_prefix("accepted")), [
    "accepted L|kak|他kak", "accepted L|\\a|s2", "accepted L|ka|2ka",
  ])
}

///|
test "ReplaceLast は、入力中の打鍵の最後の文字だけを置き換える" {
  let s = Session::new()
  ignore(s.press(ReplaceLast('が')))
  assert_eq(s.state, Empty)
  s.type_("かか")
  s.idle()
  ignore(s.press(ReplaceLast('が')))
  s.idle()
  assert_eq(s.state.raw(), Some("かが"))
  ignore(s.press(Convert))
  ignore(s.press(ReplaceLast('か')))
  ignore(s.press(Commit))
  assert_eq(s.committed.to_string(), "1かが")
}
