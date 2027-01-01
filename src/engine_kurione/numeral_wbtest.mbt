///|
test "漢数字を算用数字にする" {
  let numbers = [
    ("二", "2"),
    ("十", "10"),
    ("二十三", "23"),
    ("六百", "600"),
    ("千二百五", "1205"),
    ("一万五千", "1万5000"),
    ("十万", "10万"),
    ("三〇二", "302"),
  ]
  for entry in numbers {
    let (kanji, arabic) = entry
    assert_eq(to_arabic(kanji), Some(arabic))
  }
  for kanji in ["二三", "万", "〇十"] {
    assert_eq(to_arabic(kanji), None)
  }
}

///|
test "助数詞の付いた漢数字だけを、算用数字にする" {
  let number = (reading, surface) => word(reading, 0, surface, left=7, right=7)
  let dictionary = dictionary([
    number("に", "二"),
    number("さん", "三"),
    number("にじゅう", "二十"),
    number("じゅう", "十"),
    word("ほん", 0, "本", left=8, right=8),
    word("ぼん", 0, "本", left=8, right=8),
    word("さんぼん", 0, "三本"),
    word("なん", 0, "何"),
    word("と", 0, "と"),
  ])
  let arabic = (symbols : String) => {
    let lattice = Lattice::new(dictionary, symbols.to_array())
    arabic_numerals(lattice, lattice.paths(1)[0]).map(path => path.text)
  }
  assert_eq(arabic("nihonto"), Some("2本と"))
  assert_eq(arabic("nijuusanbon"), Some("23本"))
  assert_eq(arabic("sanbontonihon"), Some("3本と2本"))
  assert_eq(arabic("santo"), None)
  assert_eq(arabic("nannjuuhon"), None)
}
