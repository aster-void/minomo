///|
/// `<打鍵>` に変換し、候補が 2 つあるエンジン
priv struct Fake {}

///|
impl @engine.Engine for Fake with fn reading(_, input) {
  input.symbols
}

///|
impl @engine.Engine for Fake with fn live(_, input) {
  let length = input.symbols.length()
  {
    text: input.symbols,
    ends: Array::makei(length, i => i + 1),
    others: [],
    suggestions: [],
  }
}

///|
impl @engine.Engine for Fake with fn convert(_, input) {
  @engine.Candidates::plain("1\{input.symbols}", ["2\{input.symbols}"])
}

///|
impl @engine.Engine for Fake with fn accepted(_, _, _) {
  ()
}

///|
/// 10 ms おきに `commands` を打ったときに記録する行。`Commit` で確定する。
fn record(
  commands : Array[@core.Command],
  wait~ : UInt64 = 10,
) -> Array[String] raise @engine.EngineError {
  let lines = []
  let mut now : UInt64 = 0
  let record = Record::new(
    append=line => {
      lines.push(line)
      true
    },
    now=() => now,
  )
  let mut state : @core.State = Empty
  for command in commands {
    let key : @key.Key = match command {
      Insert(c) => Char(c)
      Convert => Space
      Commit => Enter
      DeleteBack => Backspace
      _ => Unknown
    }
    let step = @plugins.Plugin::on_key(
      record,
      {
        press: { key, modifiers: @key.no_modifiers, },
        command,
        raw: state.raw(),
        live: None,
        left: "",
        right: "",
        selection: None,
        reading: raw => raw,
      },
      next=event => @core.handle(state, Fake::{ }, "左", event.command),
    )
    state = step.state
    now += wait
  }
  lines
}

///|
test "直した入力だけを記録する" {
  assert_eq(record([Insert('a'), Commit]), [])
  assert_eq(record([Insert('a'), Convert, Commit]), [])
  inspect(
    record([Insert('a'), Insert('b'), DeleteBack, Commit]).join(""),
    content=(
      #|{"at":0,"left":"左","keys":[["a",0],["b",10],["Backspace",20],["Enter",30]],"typed":"a","committed":"a"}
      #|
    ),
  )
  inspect(
    record([Insert('a'), Convert, Convert, Insert('b'), Commit]).join(""),
    content=(
      #|{"at":0,"left":"左","keys":[["a",0],["Space",10],["Space",20],["b",30]],"typed":"a","committed":"2a","candidates":["1a","2a","a"],"selected":1}
      #|
    ),
  )
  assert_eq(record([Insert('a'), Replace("ア"), Commit]).length(), 1)
  // 確定するまでに時間がかかった
  assert_eq(
    record([Insert('a'), Convert, Commit], wait=HESITATION_MS).length(),
    1,
  )
}
