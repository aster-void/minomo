///|
/// 打鍵に対して加わる候補を `🎷 (サックス)` の形で返す。エンジンの候補は `変換結果` と ❤️
fn candidates(
  typed : String,
  purpose~ : @plugins.Purpose = Candidates,
) -> Array[String] raise {
  let { candidates, .. } = @plugins.Plugin::on_convert(
    @emoji.Emoji::new(),
    { left: "", symbols: @plugins.typed_symbols(typed), purpose, },
    next=request => {
      symbols: request.symbols,
      candidates: @engine.Candidates::plain("変換結果", ["❤️"]),
      suggestions: [],
      ends: [],
    },
  )
  assert_eq(candidates.first.text, "変換結果")
  assert_eq(candidates.rest[0].text, "❤️")
  candidates.rest[1:]
  .to_owned()
  .map(c => "\{c.text} (\{c.description.unwrap_or("")})")
}

///|
test "読みの完全一致・前方一致・部分一致の順に加える" {
  assert_eq(candidates("sakkusu"), ["🎷 (サックス)"])
  assert_eq(candidates("sakkus"), [])
  assert_eq(candidates("sakku")[0], "🎷 (サックス)")
  assert_eq(candidates("susi"), ["🍣 (すし)"])
  assert_true(candidates("sofon").contains("🎷 (サックス)"))
  assert_eq(candidates("neko")[:2].to_owned(), [
    "🐈 (ネコ)", "🐈‍⬛ (黒猫)",
  ])
  assert_eq(candidates("neko").length(), 8)
}

///|
test "多くの絵文字に共通する読みでは、名前に読みを含む絵文字を先に出す" {
  assert_eq(candidates("hata")[:3].to_owned(), [
    "🏴 (黒旗)", "🏳️ (白旗)", "🚩 (三角の旗)",
  ])
}

///|
test "加えない打鍵" {
  for typed in ["a", "nekodesu", ""] {
    assert_eq(candidates(typed), [])
  }
  assert_eq(candidates("neko", purpose=Live), [])
  assert_false(candidates("ha-to").iter().any(c => c.has_prefix("❤️ ")))
}

///|
test "綴りは絵文字ごとに違う" {
  let names = Set([])
  for entry in @emoji.entries() {
    assert_false(entry.names is [])
    for name in entry.names {
      assert_true(names.insert_and_check(name))
    }
  }
}

///|
test "人を指差している手" {
  for typed in ["yubisasu", "yubisashi"] {
    assert_true(candidates(typed).any(c => c.has_prefix("🫵")))
  }
}

///|
test "読みと完全に一致した絵文字は、ほかの候補より前に出す" {
  let { candidates, .. } = @plugins.Plugin::on_convert(
    @emoji.Emoji::new(),
    {
      left: "",
      symbols: @plugins.typed_symbols("kirakira"),
      purpose: Candidates,
    },
    next=request => {
      symbols: request.symbols,
      candidates: @engine.Candidates::plain("甲", ["乙", "丙", "丁", "✨"]),
      suggestions: [],
      ends: [],
    },
  )
  assert_eq(candidates.rest[:6].to_owned().map(c => c.text), [
    "乙", "✨", "🌟", "💖", "丙", "丁",
  ])
}
