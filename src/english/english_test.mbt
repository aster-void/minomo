///|
test "is_in_sentence" {
  for
    left in [
      "I told ", "I told you", "let me ", "the notion of ", "Don't panic, ", "これは the notion of ",
      "one\nI'm sure ",
    ] {
    assert_true(@english.is_in_sentence(left), msg=left)
  }
  for
    left in [
      "", "printer ", "the ", "GitHub Actions ", "Visual Studio Code ", "US IT ",
      "I told と", "I told you\n", "I told you。printer ",
    ] {
    assert_false(@english.is_in_sentence(left), msg=left)
  }
}
