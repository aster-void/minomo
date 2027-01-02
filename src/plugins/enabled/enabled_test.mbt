///|
fn key_middlewares() -> Array[&@plugins.KeyMiddleware] {
  @enabled.key_middlewares()
}

///|
fn converters(
  format~ : @config.Format = @config.Config::default().format,
) -> Array[&@plugins.ConvertMiddleware] {
  @enabled.convert_middlewares(format)
}

///|
/// 入力をそのまま変換結果にするエンジン
priv struct Echo {}

///|
impl @engine.Engine for Echo with fn live(_, input) {
  let length = input.symbols.length()
  {
    text: input.symbols,
    reading: input.symbols,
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
test "エンジンの入力と変換結果を、有効なプラグインで加工する" {
  let echo = Echo::{ }
  let engine = @plugins.plug(echo, converters())
  let input : @engine.Input = { left: "API", symbols: "重さ/=10kg,", }
  // `/=` は 1 つの記号になるので、まとめて削除する
  assert_eq(engine.live(input), {
    text: " 重さ≠10 kg、",
    reading: " 重さ≠10 kg、",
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
}

///|
test "記号と絵文字の候補を、エンジンの候補に加える" {
  let engine = @plugins.plug(Echo::{ }, converters())
  let texts = symbols => {
    let { first, rest, } = engine.convert({ left: "", symbols, })
    [first, ..rest].map(c => (c.text, c.description))
  }
  assert_eq(texts("mugendai"), [
    ("mugendai", None),
    ("mugendai2", None),
    // U+FE0F の有無で見た目が違う
    ("♾️", Some("無限大")),
    ("∞", Some("無限大記号")),
    ("♾", Some("無限大")),
  ])
}

///|
test "エンジンの候補と同じ文字列には、説明だけを加える" {
  let engine = @plugins.plug(Echo::{ }, converters())
  let { first, .. } = engine.convert({ left: "", symbols: "->", })
  assert_eq(first.text, "→")
  assert_true(first.description is Some(_))
}

///|
test "Backspace の区切りは、1 つの記号にした打鍵をまとめる" {
  let engine = @plugins.plug(Echo::{ }, converters())
  let ends = symbols => engine.live({ left: "", symbols, }).ends
  assert_eq(ends("a......b"), [1, 4, 7, 8])
  assert_eq(ends("a\\neqb"), [1, 5, 6])
  assert_eq(ends("か゛く"), [2, 3])
  assert_eq(ends("I am"), [1, 2, 3, 4])
}

///|
test "設定で書式を選ぶ" {
  let format : @config.Format = {
    space_japanese_english: false,
    space_units: false,
    space_parentheses: false,
    names: true,
    ellipsis: "…",
  }
  let engine = @plugins.plug(Echo::{ }, converters(format~))
  assert_eq(
    engine.live({ left: "", symbols: "重さ10kg(約)...", }).text,
    "重さ10kg(約)…",
  )
}

///|
test "空白で区切った区間に日本語が無ければ、記号を打鍵のままにする" {
  let echo = Echo::{ }
  let engine = @plugins.plug(echo, converters())
  let input = (symbols : String) => @engine.Input::{ left: "", symbols, }
  assert_eq(engine.live(input("pen a->b, a")), {
    text: "pen a->b, a",
    reading: "pen a->b, a",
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
}

///|
test "書式のプラグインは、打鍵の空白の隣に空白を重ねない" {
  let engine = @plugins.plug(Echo::{ }, converters())
  let text = symbols => engine.live({ left: "", symbols, }).text
  assert_eq(text("かな pen かな"), "かな pen かな")
  assert_eq(text("重さ 10 kg"), "重さ 10 kg")
  assert_eq(text("かな (かな) かな"), "かな (かな) かな")
}

///|
test "Tab と矢印キーで候補を選ぶ" {
  let engine = @plugins.plug(Echo::{ }, converters())
  // 打鍵した後の未確定文字列
  let press = (keys : Array[@key.Press]) => {
    let session = @session.Session::new(engine, key_middlewares())
    let mut shown = ""
    for key in keys {
      for effect in session.handle(Key(key)) {
        if effect is Preedit(Some({ text, .. })) {
          shown = text
        }
      }
    }
    shown
  }
  let ka = @key.Char('か').press()
  let tab = @key.Tab.press()
  assert_eq(press([ka, tab]), "か 2")
  assert_eq(press([ka, @key.Down.press()]), "か 2")
  assert_eq(press([ka, tab, @key.Tab.press(shift=true)]), "か")
  assert_eq(press([ka, tab, @key.Up.press()]), "か")
}

///|
test "英単語の途中に打った文字は、アプリに渡す" {
  let engine = @plugins.plug(Echo::{ }, converters())
  let is_passed = (left : String, right : String, c : Char) => {
    let session = @session.Session::new(engine, key_middlewares())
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
  let engine = @plugins.plug(Echo::{ }, converters())
  let text = (left, symbols) => engine.live({ left, symbols, }).text
  assert_eq(text("I told you", ","), ",")
  assert_eq(text("I told you", ",それ"), "、それ")
  assert_eq(text("printer", ","), "、")
}
