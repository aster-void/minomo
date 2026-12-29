///|
fn preprocess(raw : String) -> String {
  let symbols = @plugins.Plugin::preprocess(@symbols.Ligature::{ }, raw)
  @plugins.Plugin::preprocess(@symbols.Punctuation::{ }, symbols)
}

///|
test "合字" {
  inspect(preprocess("migi->hidari"), content="migi→hidari")
  inspect(preprocess("a<->b<-c"), content="a↔b←c")
  inspect(preprocess("puzzle"), content="puzzle")
  inspect(preprocess("......"), content="……")
  inspect(preprocess("uezksitazj"), content="ue↑sita↓")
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
    ("a//b/c", "a∥b・c"),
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
    ("a,./b/c,d/e.", "a、./b/c、d・e。"),
    ("a/b.c", "a・b。c"),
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
}

///|
test "変換結果の記号の表記" {
  let spelling = @symbols.Spelling::{ table: [("…", "...")], }
  let text = @plugins.Plugin::postprocess(spelling, left="", "ええ……？")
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
    let word_dot = @symbols.WordDot::{ }
    assert_eq(@plugins.Plugin::postprocess(word_dot, left~, text), expected)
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
    let mark = @symbols.SoundMark::{ }
    assert_eq(@plugins.Plugin::preprocess(mark, case.0), case.1)
  }
}
