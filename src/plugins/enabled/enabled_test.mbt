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
    is_english=word => ["I", "am", "a", "pen", "12"].contains(word),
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
    others: [],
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
    others: [],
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
test "空白で区切った区間に日本語が無ければ、記号を打鍵のままにする" {
  let echo = Echo::{ accepted: [], }
  let engine = @plugins.plug(echo, plugins())
  let input = (symbols : String) => @engine.Input::{ left: "", symbols, }
  assert_eq(engine.live(input("pen a->b, a")), {
    text: "pen a->b, a",
    ends: [1, 2, 3, 4, 5, 7, 8, 9, 10, 11],
    others: [],
    suggestions: [],
  })
  let texts = symbols => {
    let { first, rest, } = engine.convert(input(symbols))
    [first, ..rest].map(c => c.text)
  }
  assert_eq(texts("I am a pen."), ["I am a pen.", "I am a pen.2"])
  assert_eq(texts("それ,これ I am, a.b."), [
    "それ、これ I am, a.b.", "それ、これ I am, a.b.2",
  ])
  assert_eq(texts("a -> かな->な"), [
    "a -> かな→な", "a -> かな->な", "a -> かな→な 2",
  ])
  // 綴りから作った記号は、打鍵のままにしない
  assert_eq(texts("\\alpha a."), ["α a.", "α a.2"])
  // パスは空白で終わる
  assert_eq(texts("~/pen かな/かな")[0], "~/pen かな/かな")
  let { text, suggestions, .. } = engine.live(input("\\alp \\saxophon"))
  assert_eq(text, "\\alp \\saxophon")
  assert_eq(suggestions.map(c => c.text), ["\\alp 🎷"])
  engine.accepted(input("a->b pen"), "確定")
  assert_eq(echo.accepted, [("a→b pen", "確定")])
}

///|
test "書式のプラグインは、打鍵の空白の隣に空白を重ねない" {
  let engine = @plugins.plug(Echo::{ accepted: [], }, plugins())
  let text = symbols => engine.live({ left: "", symbols, }).text
  assert_eq(text("かな pen かな"), "かな pen かな")
  assert_eq(text("重さ 10 kg"), "重さ 10 kg")
  assert_eq(text("かな (かな) かな"), "かな (かな) かな")
}

///|
test "英単語の後の Space は空白を入れ、空白の後の Space は空白を除いて変換する" {
  let echo = Echo::{ accepted: [], }
  // 打鍵した後の、未確定文字列と、変換中かどうか
  let press = (keys : Array[@key.Key], idle : Bool) => {
    let plugins = plugins()
    let session = @session.Session::new(@plugins.plug(echo, plugins), plugins)
    let mut shown = ("", false)
    for key in keys {
      let effects = session.handle(Key({ key, modifiers: @key.no_modifiers, }))
      if idle {
        effects.append(session.idle())
      }
      for effect in effects {
        if effect is Preedit(Some({ text, converted, })) {
          shown = (text, converted)
        }
      }
    }
    shown
  }
  let keys = (typed : String) => {
    typed
    .iter()
    .map(c => if c == ' ' { @key.Key::Space } else { Char(c) })
    .to_array()
  }
  let cases = [
    ("pen ", "pen ", false),
    ("pen a ", "pen a ", false),
    ("かpen ", "か pen ", false),
    ("pen 12 ", "pen 12 ", false),
    ("Neko ", "Neko ", false),
    ("pen  ", "pen", true),
    ("pen   ", "pen2", true),
    ("pen a  ", "pen a", true),
    // ライブ変換が英単語で終わらなくても、打鍵が英単語なら空白を入れる
    ("am ", "am ", false),
    ("かな ", "かな", true),
    ("pe ", "pe", true),
    ("12 ", "12", true),
    // 英単語と区切りの記号
    ("pen, ", "pen, ", false),
    ("Neko! ", "Neko! ", false),
    ("Neko?! ", "Neko?! ", false),
    ("Neko... ", "Neko... ", false),
    ("かpen, ", "か pen, ", false),
    ("pen, か, ", "pen, か、", true),
    ("pen,  ", "pen、", true),
    ("かな, ", "かな、", true),
    ("かam, ", "か am, ", false),
    ("12, ", "12、", true),
    ("pen 12, ", "pen 12, ", false),
    ("かpen, かな", "か pen, かな", false),
    ("pen,pen", "pen、pen", false),
    ("pen, pen,penか", "pen, pen,pen か", false),
    // 日本語に続く、打ちかけのローマ字
    ("かam ", "かam", true),
  ]
  for case in cases {
    let (typed, text, converted) = case
    assert_eq(press(keys(typed), true), (text, converted))
    // 未処理のキーがあって、ライブ変換が行われていなくても、同じ動作になる
    assert_eq(press(keys(typed), false).1, converted)
  }
  // 置き換えた後の Space は変換
  assert_true(press([..keys("pen"), F(7), Space], true).1)
  // 変換中の Backspace は、空白を除いた打鍵に戻る
  assert_eq(press([..keys("pen  "), Backspace], true), ("pen", false))
}

///|
test "英単語の途中に打った文字は、アプリに渡す" {
  let plugins = plugins()
  let engine = @plugins.plug(Echo::{ accepted: [], }, plugins)
  let is_passed = (left : String, right : String, c : Char) => {
    let session = @session.Session::new(engine, plugins)
    ignore(session.handle(Surrounding(left~, right~)))
    let press : @key.Press = { key: Char(c), modifiers: @key.no_modifiers, }
    session.handle(Key(press)).contains(PassKey)
  }
  assert_true(is_passed("fix", "s", 'e'))
  // フリック入力
  assert_false(is_passed("fix", "s", 'え'))
  for
    case in [
      ("fix", ""),
      ("fix", " s"),
      ("fix ", "s"),
      ("fix", "を"),
      ("", "s"),
    ] {
    assert_false(is_passed(case.0, case.1, 'e'))
  }
}

///|
test "英語の文に続く記号は、打鍵のままにする" {
  let engine = @plugins.plug(Echo::{ accepted: [], }, plugins())
  let text = (left, symbols) => engine.live({ left, symbols, }).text
  assert_eq(text("I told you", ","), ",")
  assert_eq(text("I told you", ",それ"), "、それ")
  assert_eq(text("printer", ","), "、")
}
