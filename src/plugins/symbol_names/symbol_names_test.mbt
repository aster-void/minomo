///|
/// `mugendai` に対する候補を `∞ (無限大記号)` の形で返す。
fn candidates(typed : String) -> Array[String] raise {
  let request : @plugins.Request = {
    left: "",
    symbols: @plugins.typed_symbols(typed),
    purpose: Candidates,
  }
  let engine : @plugins.Convert = request => {
    symbols: request.symbols,
    candidates: @engine.Candidates::plain("変換結果", []),
    suggestions: [],
    ends: [],
  }
  let response = @plugins.Plugin::on_convert(
    @symbol_names.SymbolNames::new(),
    request,
    next=engine,
  )
  response.candidates.rest.map(c => "\{c.text} (\{c.description.unwrap_or("")})")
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

///|
test "全角と半角の両方がある記号は、説明で区別する" {
  for
    case in [
      ("piriodo", "． (全角ピリオド)", ". (半角ピリオド)"),
      ("kanma", "， (全角カンマ)", ", (半角カンマ)"),
      ("sha-pu", "＃ (全角番号記号)", "# (半角番号記号)"),
    ] {
    let (typed, full, half) = case
    assert_true(candidates(typed).contains(full))
    assert_true(candidates(typed).contains(half))
  }
}
