///|
fn plugins(
  config~ : @config.Config = @config.Config::default(),
) -> Array[&@plugins.Plugin] {
  @enabled.plugins({
    platform: {
      env: _ => None,
      now: () => 0,
      read: _ => None,
      append: (_, _) => false,
    },
    config,
    config_error: None,
  })
}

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
  @engine.Candidates::plain(input.symbols, ["\{input.symbols}2"])
}

///|
impl @engine.Engine for Echo with fn accepted(self, input, output) {
  self.accepted.push((input.symbols, output))
}

///|
test "エンジンの入力と変換結果を、有効なプラグインで加工する" {
  let echo = Echo::{ accepted: [], }
  let engine = @plugins.plug(echo, plugins())
  let input : @engine.Input = { left: "API", symbols: "重さ/=10kg,", }
  assert_eq(engine.reading(input), " 重さ≠10 kg、")
  // `/=` は 1 つの記号になるので、まとめて削除する
  assert_eq(engine.live(input), {
    text: " 重さ≠10 kg、",
    ends: [1, 2, 4, 5, 6, 7, 8, 9],
  })
  assert_eq(
    engine.convert(input),
    @engine.Candidates::plain(" 重さ≠10 kg、", [" 重さ≠10 kg、2"]),
  )
  engine.accepted(input, "確定")
  assert_eq(echo.accepted, [("重さ≠10kg、", "確定")])
}

///|
test "プラグインの候補は、エンジンの候補の後ろに加える" {
  let engine = @plugins.plug(Echo::{ accepted: [], }, plugins())
  let texts = symbols => {
    let { first, rest, } = engine.convert({ left: "", symbols, })
    [first, ..rest].map(c => (c.text, c.description))
  }
  assert_eq(texts("mugendai"), [
    ("mugendai", None),
    ("mugendai2", None),
    ("∞", Some("無限大記号")),
    ("♾", Some("無限大")),
  ])
}

///|
struct Named {}

///|
impl @plugins.Plugin for Named with fn candidates(_, raw~, symbols~) {
  ignore(raw)
  [{ text: symbols, description: Some("説明"), }]
}

///|
test "エンジンの候補と同じ文字列には、説明だけを加える" {
  let engine = @plugins.plug(Echo::{ accepted: [], }, [Named::{ }])
  assert_eq(engine.convert({ left: "", symbols: "÷", }), {
    first: { text: "÷", description: Some("説明"), },
    rest: [@engine.Candidate::plain("÷2")],
  })
}
