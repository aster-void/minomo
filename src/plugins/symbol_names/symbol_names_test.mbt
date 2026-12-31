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

///|
/// エンジンの候補が 甲・乙・丙・丁 のとき、`typed` の候補の並び
fn ranked(typed : String) -> Array[String] raise {
  let { candidates, .. } = @plugins.Plugin::on_convert(
    @symbol_names.SymbolNames::new(),
    { left: "", symbols: @plugins.typed_symbols(typed), purpose: Candidates, },
    next=request => {
      symbols: request.symbols,
      candidates: @engine.Candidates::plain("甲", ["乙", "丙", "丁"]),
      suggestions: [],
      ends: [],
    },
  )
  [candidates.first, ..candidates.rest].map(c => c.text)
}

///|
test "位置を指定した記号は、第 1 候補の次あたりに出す" {
  assert_eq(ranked("migi")[:4].to_owned(), ["甲", "乙", "→", "丙"])
  assert_eq(ranked("hidari")[2], "←")
  assert_eq(ranked("ue")[2], "↑")
  assert_eq(ranked("shita")[2], "↓")
  assert_true(ranked("migiyajirushi").contains("→"))
  assert_eq(ranked("kagikakko")[1], "「」")
  assert_eq(ranked("kagi")[2], "「」")
  assert_eq(ranked("kakko")[:3].to_owned(), ["甲", "()", "（）"])
  assert_eq(ranked("yajirushi")[:5].to_owned(), [
    "甲", "←", "→", "↑", "↓",
  ])
  assert_true(!ranked("houkou").contains("→"))
}

///|
test "全角チルダと ❗" {
  assert_eq(candidates("~")[0], "〜 (波ダッシュ)")
  assert_true(candidates("~").contains("～ (全角チルダ)"))
  assert_true(candidates("!").contains("❗ (赤い感嘆符)"))
}
