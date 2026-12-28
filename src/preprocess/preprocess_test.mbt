///|
test "合字" {
  inspect(@preprocess.preprocess("migi->hidari"), content="migi→hidari")
  inspect(@preprocess.preprocess("a<->b<-c"), content="a↔b←c")
  inspect(@preprocess.preprocess("......"), content="……")
  inspect(@preprocess.preprocess("uezksitazj"), content="ue↑sita↓")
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
    assert_eq(@preprocess.preprocess(case.0), case.1)
  }
}

///|
test "約物" {
  inspect(@preprocess.preprocess("ra-men,[a]!"), content="ra-men、「a」！")
  inspect(@preprocess.preprocess("a<-"), content="a←")
  inspect(@preprocess.preprocess("1--3"), content="1–3")
}

///|
test "数字に挟まれた記号は変えない" {
  inspect(
    @preprocess.preprocess("2026-12-28,3.14,1/2"),
    content="2026-12-28,3.14,1/2",
  )
  inspect(@preprocess.preprocess("3."), content="3。")
}
