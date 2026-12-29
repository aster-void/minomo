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
  { text: input.symbols, ends: Array::makei(length, i => i + 1), }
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
/// 10 ms おきに `keys` を打ったときに記録する行。Enter で確定する。
fn record(
  keys : Array[@core.Key],
  wait~ : UInt64 = 10,
) -> Array[String] raise @engine.EngineError {
  let lines = []
  let mut now : UInt64 = 0
  let record = Record::{
    append: line => {
      lines.push(line)
      true
    },
    now: () => now,
    input: None,
  }
  let mut state : @core.State = Empty
  for key in keys {
    let step = @plugins.Plugin::on_key(
      record,
      {
        keyval: if key is Char(c) {
          c.to_int()
        } else {
          0
        },
        modifiers: 0,
        key,
        raw: state.raw(),
        selection: None,
        reading: raw => raw,
      },
      next=event => @core.handle(state, Fake::{ }, "左", event.key),
    )
    state = step.state
    now += wait
  }
  lines
}

///|
test "直した入力だけを記録する" {
  assert_eq(record([Char('a'), Enter]), [])
  assert_eq(record([Char('a'), Space, Enter]), [])
  inspect(
    record([Char('a'), Char('b'), Backspace, Enter]).join(""),
    content=(
      #|{"at":0,"left":"左","keys":[[97,0,0],[98,0,10],[0,0,20],[0,0,30]],"typed":"a","committed":"a"}
      #|
    ),
  )
  inspect(
    record([Char('a'), Space, Space, Char('b'), Enter]).join(""),
    content=(
      #|{"at":0,"left":"左","keys":[[97,0,0],[0,0,10],[0,0,20],[98,0,30]],"typed":"a","committed":"2a","candidates":["1a","2a","a"],"selected":1}
      #|
    ),
  )
  assert_eq(record([Char('a'), Replace("ア"), Enter]).length(), 1)
  // 確定するまでに時間がかかった
  assert_eq(record([Char('a'), Space, Enter], wait=HESITATION_MS).length(), 1)
}
