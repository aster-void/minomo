///|
/// 入力をそのまま変換結果にし、確定した文字列を記録するエンジン
priv struct Echo {
  accepted : Array[(String, String)]
}

///|
impl @engine.Engine for Echo with fn reading(_, input) {
  input.symbols
}

///|
impl @engine.Engine for Echo with fn live(_, input) {
  let length = input.symbols.length()
  { text: input.symbols, ends: Array::makei(length, i => i + 1), }
}

///|
impl @engine.Engine for Echo with fn convert(_, input) {
  { first: input.symbols, rest: ["\{input.symbols}2"], }
}

///|
impl @engine.Engine for Echo with fn accepted(self, input, output) {
  self.accepted.push((input.symbols, output))
}

///|
test "エンジンの入力と変換結果を、有効なプラグインで加工する" {
  let echo = Echo::{ accepted: [], }
  let engine = @plugins.plug(echo, @enabled.plugins())
  let input : @engine.Input = { left: "API", symbols: "重さ/=10kg,", }
  assert_eq(engine.reading(input), " 重さ≠10 kg、")
  // `/=` は 1 つの記号になるので、まとめて削除する
  assert_eq(engine.live(input), {
    text: " 重さ≠10 kg、",
    ends: [1, 2, 4, 5, 6, 7, 8, 9],
  })
  assert_eq(engine.convert(input), {
    first: " 重さ≠10 kg、",
    rest: [" 重さ≠10 kg、2"],
  })
  engine.accepted(input, "確定")
  assert_eq(echo.accepted, [("重さ≠10kg、", "確定")])
}
