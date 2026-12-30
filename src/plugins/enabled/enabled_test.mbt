///|
fn plugins(
  config~ : @config.Config = @config.Config::default(),
) -> Array[&@plugins.Plugin] {
  @enabled.plugins(
    {
      platform: {
        env: _ => None,
        now: () => 0,
        read: _ => None,
        append: (_, _) => false,
      },
      config,
      config_error: None,
    },
    is_english=(word, unfinished) => {
      ["I", "am", "a", "pen"]
      .iter()
      .any(w => w == word || (unfinished && w.has_prefix(word)))
    },
  )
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
  {
    text: input.symbols,
    ends: Array::makei(length, i => i + 1),
    suggestions: [],
  }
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
    suggestions: [],
  })
  assert_eq(
    engine.convert(input),
    @engine.Candidates::plain(" 重さ≠10 kg、", [
      " 重さ/=10 kg、", " 重さ≠10 kg、2",
    ]),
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
    // U+FE0F の有無で見た目が違う
    ("♾️", Some("無限大")),
  ])
}

///|
test "エンジンの候補と同じ文字列には、説明だけを加える" {
  let engine = @plugins.plug(Echo::{ accepted: [], }, plugins())
  let { first, .. } = engine.convert({ left: "", symbols: "->", })
  assert_eq(first.text, "→")
  assert_true(first.description is Some(_))
}

///|
test "Backspace の区切りは、1 つの記号にした打鍵をまとめる" {
  let engine = @plugins.plug(Echo::{ accepted: [], }, plugins())
  let ends = symbols => engine.live({ left: "", symbols, }).ends
  assert_eq(ends("a......b"), [1, 4, 7, 8])
  assert_eq(ends("a\\neqb"), [1, 5, 6])
  assert_eq(ends("か゛く"), [2, 3])
  assert_eq(ends("I am"), [1, 2, 3, 4])
}

///|
test "設定で書式を選ぶ" {
  let config = @config.Config::default()
  let format : @config.Format = {
    space_japanese_english: false,
    space_units: false,
    space_parentheses: false,
    names: true,
    ellipsis: "…",
  }
  let engine = @plugins.plug(
    Echo::{ accepted: [], },
    plugins(config={ ..config, format, }),
  )
  assert_eq(
    engine.live({ left: "", symbols: "重さ10kg(約)...", }).text,
    "重さ10kg(約)…",
  )
}

///|
test "空白で区切った打鍵のうち、英単語でないものだけを変換する" {
  let echo = Echo::{ accepted: [], }
  let engine = @plugins.plug(echo, plugins())
  let input = (symbols : String) => @engine.Input::{ left: "", symbols, }
  assert_eq(engine.live(input("pen a->b a")), {
    text: "pen a→b a",
    ends: [1, 2, 3, 4, 5, 7, 8, 9, 10],
    suggestions: [],
  })
  // 打っている途中の英単語は、末尾だけ英単語とみなす
  assert_eq(engine.live(input("I->pe pe->")).text, "I→pe pe→")
  let texts = symbols => {
    let { first, rest, } = engine.convert(input(symbols))
    [first, ..rest].map(c => c.text)
  }
  assert_eq(texts("kana a pen"), ["kana a pen", "kana2 a pen"])
  assert_eq(texts("kana kaki"), ["kana kaki", "kana kaki2", "kana2 kaki"])
  assert_eq(texts("I am a pen."), ["I am a pen."])
  // 語が英単語なら、続く記号も打鍵のまま残す
  assert_eq(texts("I am a->pen"), ["I am a->pen"])
  assert_eq(texts("pen neko"), ["pen neko", "pen neko2"])
  let { text, suggestions, .. } = engine.live(input("\\alp \\saxophon"))
  assert_eq(text, "\\alp \\saxophon")
  assert_eq(suggestions.map(c => c.text), ["\\alp 🎷"])
  engine.accepted(input("a->b pen"), "確定")
  assert_eq(echo.accepted, [("a→b pen", "確定")])
}
