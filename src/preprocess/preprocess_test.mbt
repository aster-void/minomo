///|
test "合字" {
  inspect(@preprocess.preprocess("migi->hidari"), content="migi→hidari")
  inspect(@preprocess.preprocess("a<->b<-c"), content="a↔b←c")
  inspect(@preprocess.preprocess("......"), content="……")
  inspect(@preprocess.preprocess("uezksitazj"), content="ue↑sita↓")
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
