///|
test "英単語とカタカナの語" {
  let words = @e2k.loanwords(
    "{\"word\": \"page\", \"kata\": [\"ページ\"]}\n{\"word\": \"server\", \"kata\": [\"サーバ\", \"サーバー\"]}\n",
  )
  assert_eq(words, [
    ("page", ["ページ"]),
    ("server", ["サーバ", "サーバー"]),
  ])
}
