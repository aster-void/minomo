///|
test "read" {
  let cases = [
    ("kyouhaiitenki", "きょうはいいてんき", ""),
    ("kitte", "きって", ""),
    ("matcha", "まtちゃ", ""),
    ("konnnichiha", "こんにちは", ""),
    ("konnichiha", "こんいちは", ""),
    ("kan'i", "かんい", ""),
    ("shinyou", "しにょう", ""),
    ("kanpai", "かんぱい", ""),
    ("iitenk", "いいてん", "k"),
    ("hon", "ほん", ""),
    ("honn", "ほん", ""),
    ("sh", "", "sh"),
    ("ra-men、", "らーめん、", ""),
    ("n-", "んー", ""),
    ("ラ-", "ラー", ""),
    ("-5do", "-5ど", ""),
    ("2026-12-28", "2026-12-28", ""),
    ("API-", "API-", ""),
    ("vim9", "ゔぃm9", ""),
    ("API", "API", ""),
  ]
  for case in cases {
    let (raw, kana, pending) = case
    let reading = read(raw)
    assert_eq((reading.kana, reading.pending), (kana, pending))
  }
}

///|
test "to_katakana" {
  assert_eq(to_katakana("らーめんabc、ゔ"), "ラーメンabc、ヴ")
}
