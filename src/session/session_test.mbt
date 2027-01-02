///|
/// `<打鍵>` に変換し、候補が 2 つあるエンジン。`\` には予測を 1 つ返す。打鍵に `!` があれば失敗する。
priv struct Fake {}

///|
fn check(input : @engine.Input) -> Unit raise @engine.EngineError {
  if input.symbols.contains("!") {
    raise EngineError("broken")
  }
}

///|
impl @engine.Engine for Fake with fn live(_, input) {
  check(input)
  let length = input.symbols.length()
  {
    text: "<\{input.left}|\{input.symbols}>",
    reading: input.symbols,
    ends: Array::makei(length, i => i + 1),
    others: [],
    suggestions: if input.symbols == "\\" {
      [@engine.Candidate::plain("予測")]
    } else {
      []
    },
  }
}

///|
impl @engine.Engine for Fake with fn convert(_, input) {
  check(input)
  @engine.Candidates::plain("1\{input.symbols}", ["2\{input.symbols}"])
}

///|
fn session(notice? : String) -> @session.Session {
  @session.Session::new(Fake::{ }, [], notice?)
}

///|
fn press(session : @session.Session, key : @key.Key) -> Array[@session.Effect] {
  session.handle(Key({ key, modifiers: @key.no_modifiers, }))
}

///|
test "確定と表示を指示する" {
  let s = session()
  assert_eq(s.handle(Surrounding(left="左", right="")), [])
  assert_eq(press(s, Char('a')), [
    Preedit(Some({ text: "a", converted: false, })),
  ])
  let candidates = @engine.Candidates::plain("<左|a>", ["a"])
  assert_eq(s.idle(), [
    Candidates(Some({ candidates, index: None, })),
    Preedit(Some({ text: "<左|a>", converted: false, })),
  ])
  assert_eq(s.idle(), [])
  let candidates = @engine.Candidates::plain("<左|a>", ["a", "1a", "2a"])
  assert_eq(s.handle(Command(Expand)), [
    Candidates(Some({ candidates, index: Some(0), })),
    Preedit(Some({ text: "<左|a>", converted: true, })),
  ])
  assert_eq(s.handle(Command(Select(3))), [
    Candidates(Some({ candidates, index: Some(3), })),
    Preedit(Some({ text: "2a", converted: true, })),
  ])
  assert_eq(press(s, Unknown), [
    Commit("2a"),
    Candidates(None),
    Preedit(None),
    PassKey,
  ])
  assert_eq(press(s, Enter), [PassKey])
}

///|
test "予測は、選択中の番号なしで表示する" {
  let s = session()
  ignore(press(s, Char('\\')))
  assert_eq(s.idle(), [
    Candidates(
      Some({
        candidates: @engine.Candidates::plain("予測", ["\\"]),
        index: None,
      }),
    ),
    Preedit(Some({ text: "<|\\>", converted: false, })),
  ])
  assert_eq(s.handle(Command(Select(0))), [
    Candidates(
      Some({
        candidates: @engine.Candidates::plain("予測", ["\\"]),
        index: Some(0),
      }),
    ),
    Preedit(Some({ text: "予測", converted: true, })),
  ])
}

///|
test "Space は、入力中なら空白を入れ、ほかは確定してからアプリに渡す" {
  let s = session()
  assert_eq(press(s, Space), [PassKey])
  ignore(press(s, Char('a')))
  for typed in ["a ", "a  "] {
    assert_eq(press(s, Space), [
      Preedit(Some({ text: typed, converted: false, })),
    ])
  }
  ignore(s.handle(Command(Replace("あ"))))
  assert_eq(press(s, Space), [
    Commit("あ"),
    Candidates(None),
    Preedit(None),
    PassKey,
  ])
}

///|
test "修飾キーとの組み合わせは、確定してからアプリに渡す" {
  let s = session()
  ignore(press(s, Char('a')))
  let modifiers = { ..@key.no_modifiers, control: true, }
  assert_eq(s.handle(Key({ key: Char('a'), modifiers, })), [
    Commit("<|a>"),
    Preedit(None),
    PassKey,
  ])
}

///|
test "アプリが左文脈を知らせなければ、続けて確定した文字列を左文脈にする" {
  let s = session()
  let commit = (c : Char) => {
    ignore(press(s, Char(c)))
    press(s, Enter)[0]
  }
  assert_eq(commit('a'), Commit("<|a>"))
  assert_eq(commit('b'), Commit("<<|a>|b>"))
  // アプリに渡したキーで、カーソルが動いたかもしれない
  assert_eq(press(s, Unknown), [PassKey])
  assert_eq(commit('c'), Commit("<|c>"))
  ignore(s.handle(Surrounding(left="左", right="")))
  assert_eq(press(s, Enter), [PassKey])
  assert_eq(commit('d'), Commit("<左|d>"))
}

///|
test "フォーカスが戻ったら、アプリが最後に知らせた文章を左文脈にする" {
  let s = session()
  let commit = () => {
    ignore(press(s, Char('a')))
    press(s, Enter)[0]
  }
  ignore(s.handle(Surrounding(left="左", right="")))
  assert_eq(commit(), Commit("<左|a>"))
  ignore(s.handle(Reset))
  assert_eq(commit(), Commit("<左|a>"))
  // 文章を知らせないアプリに移る
  ignore(s.handle(Reset))
  ignore(s.handle(SupportsSurrounding(false)))
  assert_eq(commit(), Commit("<|a>"))
  assert_eq(commit(), Commit("<<|a>|a>"))
  ignore(s.handle(Reset))
  ignore(s.handle(SupportsSurrounding(true)))
  assert_eq(commit(), Commit("<左|a>"))
}

///|
test "パスワード欄では、キーをアプリに渡す" {
  let s = session()
  assert_eq(s.handle(Secret(true)), [])
  assert_eq(press(s, Char('a')), [PassKey])
  assert_eq(s.idle(), [])
}

///|
test "フォーカスが外れたら、未確定文字列の表示を変えずに破棄する" {
  let s = session()
  ignore(press(s, Char('a')))
  ignore(s.idle())
  assert_eq(s.handle(Reset), [Candidates(None)])
  assert_eq(press(s, Enter), [PassKey])
}

///|
test "エンジンの失敗は、打鍵を残して表示する" {
  let s = session()
  ignore(press(s, Char('!')))
  assert_eq(press(s, Enter), [Message(Some("broken"))])
  assert_eq(press(s, Backspace), [Preedit(None), Message(None)])
}

///|
test "起動時の警告は、入力中だけ表示する" {
  let s = session(notice="config.toml")
  assert_eq(press(s, Char('a')), [
    Preedit(Some({ text: "a", converted: false, })),
    Message(Some("config.toml")),
  ])
  assert_eq(press(s, Enter), [Commit("<|a>"), Preedit(None), Message(None)])
}

///|
test "候補を選び始める前から、候補を出す" {
  let s = session()
  let preedit = (text, converted) => {
    @session.Effect::Preedit(Some({ text, converted, }))
  }
  ignore(press(s, Char('a')))
  let candidates = @engine.Candidates::plain("<|a>", ["a"])
  assert_eq(s.idle(), [
    Candidates(Some({ candidates, index: None, })),
    preedit("<|a>", false),
  ])
  // 変換が追いつくまで、前の候補を残す
  assert_eq(press(s, Char('b')), [preedit("<|a>b", false)])
  assert_eq(s.handle(Command(Accept("a"))), [])
  ignore(s.idle())
  assert_eq(s.handle(Command(Accept("ab"))), [
    Commit("ab"),
    Candidates(None),
    Preedit(None),
  ])
  assert_eq(s.handle(Command(Cancel)), [])
  // 候補の確定に続く入力では、変換が追いつくまで、選択中の番号なしで残す
  ignore(press(s, Char('a')))
  ignore(s.idle())
  ignore(s.handle(Command(Next)))
  let candidates = @engine.Candidates::plain("<ab|a>", ["a", "1a", "2a"])
  assert_eq(press(s, Char('b')), [
    Commit("a"),
    Candidates(Some({ candidates, index: None, })),
    preedit("b", false),
  ])
  assert_eq(s.handle(Command(Cancel)), [Candidates(None), Preedit(None)])
  // 変換できなければ、前の候補を消す
  ignore(press(s, Char('a')))
  ignore(s.idle())
  ignore(press(s, Char('!')))
  assert_eq(s.idle(), [Candidates(None), Message(Some("broken"))])
}

///|
/// 未確定文字列が無いとき、`x` 以外の文字をアプリに渡す
priv struct PassChars {}

///|
impl @plugins.KeyMiddleware for PassChars with fn on_key(_, event, next~) {
  let pass = event.raw is None && event.command is Insert(c) && c != 'x'
  next(if pass { { ..event, command: Exit, } } else { event })
}

///|
test "アプリが左文脈を知らせなければ、アプリに渡した文字と空白を左文脈に足す" {
  let s = @session.Session::new(Fake::{ }, [PassChars::{ }])
  let commit = () => {
    ignore(press(s, Char('x')))
    press(s, Enter)[0]
  }
  for key in [@key.Key::Char('a'), Char('B'), Space] {
    assert_eq(press(s, key), [PassKey])
  }
  assert_eq(commit(), Commit("<aB |x>"))
  ignore(press(s, Unknown))
  ignore(press(s, Char('a')))
  ignore(press(s, Char('b')))
  ignore(press(s, Backspace))
  assert_eq(commit(), Commit("<a|x>"))
  // 修飾キーとの組み合わせと、文字を挿入しないキーは、カーソルが動いたかもしれない
  let control = { ..@key.no_modifiers, control: true, }
  assert_eq(s.handle(Key({ key: Char('a'), modifiers: control, })), [PassKey])
  assert_eq(commit(), Commit("<|x>"))
  ignore(press(s, Char('a')))
  assert_eq(press(s, Unknown), [PassKey])
  assert_eq(commit(), Commit("<|x>"))
}
