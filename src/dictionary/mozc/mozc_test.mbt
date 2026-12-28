///|
test "Mozc の辞書のファイルを読む" {
  let words = @mozc.words("かん\t1\t2\t200\t缶\n")
  assert_eq(words.length(), 1)
  assert_eq(words[0].reading, "かん")
  assert_eq(words[0].token.surface, "缶")
  assert_eq(words[0].token.right.0, 2)
  assert_eq(words[0].token.cost, 200)
  assert_eq(
    @mozc.parts("3 名詞,一般,*,*,*,*,*\n")["名詞,一般,*,*,*,*,*"].0,
    3,
  )
  let connections = @mozc.connections("2\n0\n1\n2\n3\n")
  assert_eq(connections.size, 2)
  assert_eq(connections.costs, [0, 1, 2, 3])
}
