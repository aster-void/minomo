///|
test "split_reading は句読点の直後か、上限で区切る" {
  let long = "あ".repeat(READING_LENGTH)
  let split = (kana : String) => split_reading(kana.to_array())
  assert_eq(split("い、う。"), ["い、う。"])
  assert_eq(split("い、う。\{long}"), ["い、う。", long])
  assert_eq(split("\{long}い"), [long, "い"])
}

///|
test "split_pending" {
  let split = (kana : String) => {
    let (reading, pending) = split_pending(kana.to_array())
    (String::from_array(reading), pending)
  }
  assert_eq(split("いいてんk"), ("いいてん", "k"))
  assert_eq(split("sh"), ("", "sh"))
  assert_eq(split("まtちゃ"), ("まtちゃ", ""))
  assert_eq(split("API"), ("API", ""))
}

///|
test "to_katakana" {
  assert_eq(to_katakana("らーめんabc、ゔ"), "ラーメンabc、ヴ")
}

///|
test "split_symbols は記号の前後で区切る" {
  let split = (kana : String) => {
    split_symbols(kana.to_array()).map(part => {
      match part {
        Reading(reading) => String::from_array(reading)
        Symbol(c) => "<\{c}>"
      }
    })
  }
  assert_eq(split("あ≤い→→う、え"), [
    "あ", "<≤>", "い", "<→>", "<→>", "う、え",
  ])
  assert_eq(split(""), [])
}
