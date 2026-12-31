///|
/// 入力の後ろに `ア` か `イ` を加えて変換結果にするエンジン
priv struct Echo {}

///|
impl @engine.Engine for Echo with fn reading(_, input) {
  input.symbols
}

///|
impl @engine.Engine for Echo with fn live(_, input) {
  {
    text: "\{input.symbols}ア",
    ends: Array::makei(input.symbols.char_length(), i => i + 1),
    others: [@engine.Candidate::plain("\{input.symbols}イ")],
    suggestions: [],
  }
}

///|
impl @engine.Engine for Echo with fn convert(_, input) {
  @engine.Candidates::plain("\{input.symbols}ア", ["\{input.symbols}イ"])
}

///|
impl @engine.Engine for Echo with fn accepted(_, _, _) {
  ()
}

///|
fn open_session() -> @session.Session {
  let ctx : @ctx.Ctx = {
    platform: {
      env: _ => None,
      now: () => 0,
      read: _ => None,
      append: (_, _) => false,
    },
    config: @config.Config::default(),
    config_error: None,
  }
  let plugins = plugins(ctx, is_english=_ => false)
  @session.Session::new(
    @plugins.plug(Echo::{ }, plugins),
    plugins,
    always_lists=true,
  )
}

///|
/// 打鍵した後の、未確定文字列と候補。空白は Space、`<` は Backspace
fn press(keys : String, left~ : String = "") -> (String, Array[String]) {
  let session = open_session()
  ignore(session.handle(Surrounding(left~, right="")))
  let mut preedit = ""
  let mut texts = []
  for c in keys {
    let key : @key.Key = match c {
      ' ' => Space
      '<' => Backspace
      c => Char(c)
    }
    let effects = session.handle(Key({ key, modifiers: @key.no_modifiers, }))
    effects.append(session.idle())
    for effect in effects {
      match effect {
        Preedit(shown) => preedit = shown.map_or("", shown => shown.text)
        Candidates(Some({ candidates: { first, rest, }, .. })) =>
          texts = [first, ..rest].map(c => c.text)
        _ => ()
      }
    }
  }
  (preedit, texts)
}

///|
test "英字は打鍵のまま表示し、変換結果を候補に残す" {
  assert_eq(press("Andr"), ("Andr", ["Andr", "Andr ア", "Andr イ"]))
  // 打鍵の全体をネットミームの読みとみなした候補も、後ろに置く
  assert_eq(press("enka").1[:2].to_owned(), ["enka", "エンカ"])
  for typed in ["Hi, it's me! a->b...", "puzzle", "kyou  ", "https://a.b/c?d"] {
    assert_eq(press(typed).0, typed)
  }
}

///|
test "かなの区間だけを変換し、書式の規則を適用する" {
  assert_eq(press("これはappを").0, "これはア app をア")
  assert_eq(
    press("これは,app,をよむ!").0,
    "これは、ア app,をよむ！ア",
  )
  assert_eq(press("を", left="app").0, " をア")
  assert_eq(press("app", left="これは").0, " app")
}

///|
test "記法と、英字を含まない打鍵は変えない" {
  assert_eq(press("\\alpha").0, "α")
  assert_eq(press("\\sax").0, "\\sax")
  assert_eq(press("かな!->").0, "かな！→ア")
  assert_eq(press("かな ").0, "かなア")
}

///|
test "Backspace は、英字を 1 文字ずつ削除する" {
  assert_eq(press("kyou<").0, "kyo")
  assert_eq(press("かなkyou<<<<").0, "かなア")
}
