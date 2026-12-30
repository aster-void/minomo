///|
fn preprocess(typed : String) -> String raise {
  let plugins : Array[&@plugins.Plugin] = [
    @symbols.Ligature::{ },
    @symbols.Punctuation::{ },
    @symbols.SoundMark::{ },
  ]
  @plugins.preprocess(plugins, typed).unwrap()
}

///|
/// 変換結果が `text` になるエンジンを `plugins` で包んだときの、変換結果
fn postprocess(
  plugins : Array[&@plugins.Plugin],
  left : String,
  text : String,
  typed~ : String = "",
) -> String raise {
  let mut convert : @plugins.Convert = request => {
    symbols: request.symbols,
    candidates: @engine.Candidates::plain(text, []),
    suggestions: [],
    ends: [],
  }
  for plugin in plugins.rev() {
    let next = convert
    convert = request => plugin.on_convert(request, next~)
  }
  convert({ left, symbols: @plugins.typed_symbols(typed), purpose: Live, }).candidates.first.text
}

///|
test "合字" {
  inspect(preprocess("migi->hidari"), content="migi→hidari")
  inspect(preprocess("a<->b<-c"), content="a↔b←c")
  inspect(preprocess("puzzle"), content="puzzle")
  inspect(preprocess("......"), content="……")
  inspect(preprocess("uezksitazj"), content="ue↑sita↓")
  // 子音に続く `z` は、英単語の一部
  inspect(preprocess("herzhanonnzh"), content="herzhanonn←")
}

///|
test "ほかの記号列を含む合字" {
  let cases = [
    ("a<=>b", "a⇔b"),
    ("a<=b>=c", "a≤b≥c"),
    ("a===b!==c", "a≡b≢c"),
    ("a<-->b<--c-->d", "a⟷b⟵c⟶d"),
    ("a<==>b<==c==>d", "a⟺b⟸c⟹d"),
    ("3zx4z[a]z][b]", "3×4『a」』「b」"),
    ("a</-b-/>c", "a↚b↛c"),
    ("a<<<b<<c", "a⋘b≪c"),
    ("a>>>b>>c", "a⋙b≫c"),
    ("a---b--c", "a—b–c"),
    ("a//b/c", "a∥b/c"),
    ("a_|_b||c||", "a⊥b‖c‖"),
    ("a|>b<|c|-d|=e", "a▷b◁c⊢d⊨e"),
    ("a:=b=:c::d", "a≔b≕c∷d"),
    ("a/\\b\\/c", "a∧b∨c"),
    ("a/=b~=c<>d", "a≠b≈c◇d"),
  ]
  for case in cases {
    assert_eq(preprocess(case.0), case.1)
  }
}

///|
test "約物" {
  inspect(preprocess("ra-men,[a]!"), content="ra-men、「a」！")
  inspect(preprocess("a<-"), content="a←")
  inspect(preprocess("1--3"), content="1–3")
}

///|
test "パスと URL の記号は変えない" {
  let cases = [
    ("./..", "./.."),
    ("../../a", "../../a"),
    (".../", ".../"),
    ("~/.config/a", "~/.config/a"),
    ("./src/main.rswohiraku.", "./src/main.rswohiraku。"),
    ("https://example.com/a//b", "https://example.com/a//b"),
    ("a,./b/c,d/e,.", "a、./b/c、d/e、。"),
    ("src/app.", "src/app."),
    ("https://example.com/?q=a&b=c", "https://example.com/?q=a&b=c"),
    ("https://example.com/a--b#c", "https://example.com/a--b#c"),
    ("~/foo-bar/zhao", "~/foo-bar/zhao"),
    ("https://example.com/miruno?", "https://example.com/miruno？"),
    ("src/app.tswohiraku.", "src/app.tswohiraku。"),
    ("kyou/asita.", "kyou/asita。"),
    ("kyou/asita.sore", "kyou/asita。sore"),
    // エンジンが決める
    ("kyou/asita.go", "kyou/asita.go"),
    ("a...", "a…"),
    ("a~b", "a〜b"),
  ]
  for case in cases {
    assert_eq(preprocess(case.0), case.1)
  }
}

///|
test "数字に挟まれた記号は変えない" {
  inspect(preprocess("2026-12-28,3.14,1/2"), content="2026-12-28,3.14,1/2")
  inspect(preprocess("3."), content="3。")
  inspect(preprocess("5,-6,-a"), content="5,-6、-a")
}

///|
test "変換結果の記号の表記" {
  let spelling = @symbols.spelling(old="…", new="...")
  let text = postprocess([spelling], "", "ええ……？")
  assert_eq(text, "ええ......？")
}

///|
test "英数字に挟まれた句点" {
  let cases = [
    ("", "Foo。sendToを", "Foo.sendToを"),
    ("Foo", "。sendTo", ".sendTo"),
    ("", "Foo。", "Foo。"),
    ("", "です。Foo。これ", "です。Foo。これ"),
  ]
  for case in cases {
    let (left, text, expected) = case
    let punctuation = @symbols.Punctuation::{ }
    assert_eq(postprocess([punctuation], left, text, typed="."), expected)
    // かな配列の句点
    assert_eq(postprocess([punctuation], left, text, typed="。"), text)
  }
}

///|
test "名前の中の区切り" {
  let cases = [
    ("", "レヴィ=ストロース", "レヴィ＝ストロース"),
    ("", "ミー=ゴ", "ミー＝ゴ"),
    ("サン", "=テグジュペリ", "＝テグジュペリ"),
    ("", "キー=値", "キー=値"),
    ("", "x=1", "x=1"),
  ]
  for case in cases {
    let (left, text, expected) = case
    let punctuation = @symbols.Punctuation::{ }
    assert_eq(postprocess([punctuation], left, text, typed="="), expected)
  }
}

///|
test "濁点と半濁点" {
  let cases = [
    ("か゛っこう", "がっこう"),
    ("は゜ん", "ぱん"),
    ("は゛ん", "ばん"),
    ("う゛ぃ", "ゔぃ"),
    ("か゜", "か゜"),
    ("゛あ゛", "゛あ゛"),
  ]
  for case in cases {
    assert_eq(preprocess(case.0), case.1)
  }
}

///|
test "記号を打鍵のままにした候補" {
  let candidates = (typed : String, purpose : @plugins.Purpose) => {
    let plugins : Array[&@plugins.Plugin] = [
      @symbols.RawSymbols::{ },
      @symbols.Ligature::{ },
      @symbols.Punctuation::{ },
    ]
    let mut convert : @plugins.Convert = request => {
      // エンジンは、`/` を `・` にすることがある
      let text = request.symbols.map(s => s.text).join("")
      let text = text.replace_all(old="/", new="・")
      {
        symbols: request.symbols,
        candidates: @engine.Candidates::plain(text, ["別の候補"]),
        suggestions: [],
        ends: [],
      }
    }
    for plugin in plugins.rev() {
      let next = convert
      convert = request => plugin.on_convert(request, next~)
    }
    let request : @plugins.Request = {
      left: "",
      symbols: @plugins.typed_symbols(typed),
      purpose,
    }
    let { first, rest, } = convert(request).candidates
    [first, ..rest].map(c => c.text)
  }
  assert_eq(candidates("a->b//[c],...", Candidates), [
    "a→b∥「c」、…", "a->b//[c]、…", "別の候補",
  ])
  assert_eq(candidates("a/b->c", Candidates), [
    "a・b→c", "a/b->c", "別の候補",
  ])
  assert_eq(candidates("a,b.", Candidates), ["a、b。", "別の候補"])
  assert_eq(candidates("a->b", Live), ["a→b", "別の候補"])
}

///|
test "行頭の拡張子の . は変えない" {
  let cases = [
    ("", ".rs,", ".rs、"),
    ("foo ", ".rs,", ".rs、"),
    ("", ".rsnohou,", "。rsnohou、"),
    ("です", ".ne,", "。ne、"),
    ("", "a.ne,", "a。ne、"),
  ]
  for case in cases {
    let (left, typed, expected) = case
    let mut received = ""
    ignore(
      (@symbols.Punctuation::{ } : &@plugins.Plugin).on_convert(
        { left, symbols: @plugins.typed_symbols(typed), purpose: Live, },
        next=request => {
          received = request.symbols.map(s => s.text).join("")
          {
            symbols: request.symbols,
            candidates: @engine.Candidates::plain("", []),
            suggestions: [],
            ends: [],
          }
        },
      ),
    )
    assert_eq((typed, received), (typed, expected))
  }
}
