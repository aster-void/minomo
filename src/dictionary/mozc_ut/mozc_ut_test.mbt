///|
let parts : Map[String, @dictionary.PartOfSpeech] = {
  "名詞,一般,*,*,*,*,*": PartOfSpeech(3),
}

///|
test "Mozc-UT の辞書を読む" {
  let words = @mozc_ut.words("をたげい\tヲタ芸\n", parts)
  assert_eq(words.length(), 1)
  assert_eq(words[0].reading, "をたげい")
  assert_eq(words[0].token.surface, "ヲタ芸")
  assert_eq(words[0].token.left.0, 3)
  assert_eq(words[0].token.cost, 9000)
}

///|
test "列の数が違う行を拒否する" {
  for line in ["あ\t0000\t0000\t8000\t亜", "あ"] {
    let rejected = try @mozc_ut.words(line, parts) catch {
      _ => true
    } noraise {
      _ => false
    }
    assert_true(rejected)
  }
}
