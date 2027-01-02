///|
fn candidates(
  typed : String,
  purpose~ : @plugins.Purpose = Candidates,
) -> Array[String] raise {
  let { candidates, .. } = @plugins.ConvertMiddleware::on_convert(
    @letter_styles.letter_styles,
    { left: "", symbols: @plugins.typed_symbols(typed), purpose, },
    next=request => {
      @plugins.Response::new(
        request.symbols,
        @engine.Candidates::plain("変換結果", ["❤️"]),
      )
    },
  )
  assert_eq(candidates.first.text, "変換結果")
  candidates.rest.map(c => c.text)
}

///|
test "英字1文字にギャル文字とスタイルド英字の候補を加える" {
  let a = candidates("A")
  for expected in ["🅰️", "∀", "⩜", "å", "𝑨", "𝓐"] {
    assert_true(a.contains(expected))
  }
  let c = candidates("C")
  for expected in ["€", "⊂"] {
    assert_true(c.contains(expected))
  }
  let e = candidates("E")
  for expected in ["∃", "ξ", "ℯ", "⟒"] {
    assert_true(e.contains(expected))
  }
  let o = candidates("O")
  for expected in ["0", "〇", "Ω", "Θ"] {
    assert_true(o.contains(expected))
  }
  assert_true(candidates("a").contains("𝒶"))
  assert_eq(candidates("K").last(), Some("❤️"))
  // かなとしても読める打鍵では、日本語の候補を先に出す
  assert_eq(candidates("a")[0], "❤️")
  assert_eq(candidates("ab").filter(text => text == "𝐚𝐛"), [])
}
