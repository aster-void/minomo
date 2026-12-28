///|
test "prompt" {
  assert_eq(prompt(""), "\u{EE02}。")
  assert_eq(prompt("前の行\n昨日は"), "\u{EE02}昨日は")
  let left = "\{"あ".repeat(10)}\{"い".repeat(LEFT_LENGTH)}"
  assert_eq(prompt(left), "\u{EE02}\{"い".repeat(LEFT_LENGTH)}")
}
