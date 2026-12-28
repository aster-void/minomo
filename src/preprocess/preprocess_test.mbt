///|
test "合字" {
  inspect(@preprocess.preprocess("migi->hidari"), content="migi→hidari")
  inspect(@preprocess.preprocess("a<->b<-c"), content="a↔b←c")
  inspect(@preprocess.preprocess("......"), content="……")
}

///|
test "長音・句点・入力途中の合字は変えない" {
  inspect(@preprocess.preprocess("ra-men."), content="ra-men.")
  inspect(@preprocess.preprocess("a<"), content="a<")
}
