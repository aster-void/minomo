///|
test "split_reading は句読点の直後か、上限で区切る" {
  let long = "あ".repeat(READING_LENGTH)
  assert_eq(split_reading("い、う。"), ["い、う。"])
  assert_eq(split_reading("い、う。\{long}"), ["い、う。", long])
  assert_eq(split_reading("\{long}い"), [long, "い"])
}

///|
test "split_symbols は記号の前後で区切る" {
  assert_true(
    split_symbols("あ≤い→→う、え")
    is [
      Reading("あ"),
      Symbol('≤'),
      Reading("い"),
      Symbol('→'),
      Symbol('→'),
      Reading("う、え"),
    ],
  )
  assert_true(split_symbols("") is [])
}

///|
test "prompt" {
  assert_eq(prompt("", "きょう"), "\u{EE02}。\u{EE00}キョウ\u{EE01}")
  assert_eq(
    prompt("前の行\n昨日は", "きょう"),
    "\u{EE02}昨日は\u{EE00}キョウ\u{EE01}",
  )
  assert_eq(
    prompt("論理≒", "せき"),
    "\u{EE02}論理\u{EE00}セキ\u{EE01}",
  )
  let left = "\{"あ".repeat(10)}\{"い".repeat(LEFT_LENGTH)}"
  assert_eq(
    prompt(left, "う"),
    "\u{EE02}\{"い".repeat(LEFT_LENGTH)}\u{EE00}ウ\u{EE01}",
  )
}
