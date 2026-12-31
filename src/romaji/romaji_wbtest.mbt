///|
test "to_kana" {
  let cases = [
    ("kyouhaiitenki", "きょうはいいてんき"),
    ("kitte", "きって"),
    ("matcha", "まtちゃ"),
    ("cocacya", "こかちゃ"),
    ("konnnichiha", "こんにちは"),
    ("konnichiha", "こんいちは"),
    ("kan'i", "かんい"),
    ("shinyou", "しにょう"),
    ("kanpai", "かんぱい"),
    ("iitenk", "いいてんk"),
    ("hon", "ほん"),
    ("honn", "ほん"),
    ("sh", "sh"),
    ("ra-men、", "らーめん、"),
    ("n-", "んー"),
    ("ラ-", "ラー"),
    ("-5do", "-5ど"),
    ("2026-12-28", "2026-12-28"),
    ("API-", "API-"),
    ("vim9", "ゔぃm9"),
    ("API", "API"),
  ]
  for case in cases {
    let (symbols, kana) = case
    assert_eq(to_kana(symbols.to_array()), kana)
  }
}

///|
test "nn の後が母音なら、「ん」と「んn」の両方の解釈がある" {
  let kana = symbols => units(symbols, 0).map(u => (u.length, u.kana))
  assert_eq(kana(['n', 'n', 'a']), [(2, "ん"), (1, "ん")])
  assert_eq(kana(['n', 'n', 'k']), [(2, "ん")])
  assert_eq(kana(['n', 'n']), [(2, "ん")])
}

///|
test "is_readable" {
  let readable = ["kare", "sh", "kac", ""]
  let unreadable = ["code", "google"]
  for symbols in readable {
    assert_true(is_readable(symbols.to_array(), 0))
  }
  for symbols in unreadable {
    assert_true(!is_readable(symbols.to_array(), 0))
  }
}

///|
test "to_katakana" {
  assert_eq(to_katakana("らーめんabc、ゔ"), "ラーメンabc、ヴ")
}

///|
test "to_hiragana" {
  assert_eq(to_hiragana("ラーメンabc、ヴ"), "らーめんabc、ゔ")
}
