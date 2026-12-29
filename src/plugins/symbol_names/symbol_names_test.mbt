///|
/// `mugendai` に対する候補を `∞ (無限大記号)` の形で返す。
fn candidates(raw : String) -> Array[String] {
  @plugins.Plugin::candidates(
    @symbol_names.SymbolNames::new(),
    raw~,
    symbols=raw,
  ).map(c => "\{c.text} (\{c.description.unwrap_or("")})")
}

///|
test "読みと英語名" {
  assert_eq(candidates("mugendai"), ["∞ (無限大記号)", "♾ (無限大)"])
  let em_dash = "— (em dash、全角ダッシュ)"
  assert_eq(candidates("em-dash"), [em_dash])
  assert_eq(candidates("emdash"), [em_dash])
  assert_true(candidates("dasshu").contains(em_dash))
  assert_true(candidates("-").contains(em_dash))
  assert_eq(candidates("notequalto").length(), 1)
}

///|
test "見えない字" {
  let spaces = candidates("kuuhaku")
  assert_eq(spaces[0], "\u{3000} (全角スペース)")
  assert_true(spaces.contains("\u{2009} (細いスペース、thin space)"))
}

///|
test "入力全体が読みと一致しなければ加えない" {
  for raw in ["a", "mugendaino", "mugenda", ""] {
    assert_eq(candidates(raw), [])
  }
}
