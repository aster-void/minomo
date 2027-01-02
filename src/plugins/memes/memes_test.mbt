///|
fn convert(
  purpose : @plugins.Purpose,
  typed : String,
  left~ : String = "",
) -> Array[String] raise {
  let engine : @plugins.Convert = request => {
    @plugins.Response::new(
      request.symbols,
      @engine.Candidates::plain(
        "演歌",
        if purpose is Candidates {
          ["エンカ", "塩化"]
        } else {
          []
        },
      ),
    )
  }
  let { candidates, .. } = @plugins.ConvertMiddleware::on_convert(
    @memes.memes,
    { left, symbols: @plugins.typed_symbols(typed), purpose, },
    next=engine,
  )
  [candidates.first, ..candidates.rest].map(c => c.text)
}

///|
test "入力全体が一致すれば先頭に出す" {
  assert_eq(convert(Live, "enka"), ["エンカ", "演歌"])
  assert_eq(convert(Candidates, "enka"), ["エンカ", "演歌", "塩化"])
  assert_eq(convert(Candidates, "ga"), ["演歌", "エンカ", "塩化"])
  assert_eq(convert(Live, "enkawokiku"), ["演歌"])
}

///|
test "普通の語の別表記は、普通の表記の後に出す" {
  assert_eq(convert(Candidates, "kuwasiku")[:2].to_owned(), [
    "詳しく", "kwsk",
  ])
}

///|
test "末尾の記号は打鍵のまま、途中の読点は省ける" {
  assert_eq(convert(Live, "derisha！"), ["デリシャ！", "演歌"])
  assert_eq(convert(Live, "essoudana"), ["演歌"])
  assert_eq(convert(Live, "ossoudana"), ["おっ、そうだな", "演歌"])
  assert_eq(convert(Live, "oxtu、soudana。"), [
    "おっ、そうだな。", "演歌",
  ])
  assert_eq(convert(Live, "oo、"), ["おお、", "演歌"])
}

///|
test "左文脈が文の途中なら対象にしない" {
  assert_eq(convert(Live, "enka", left="好きな"), ["演歌"])
  assert_eq(convert(Live, "enka", left="見て。"), ["エンカ", "演歌"])
  assert_eq(convert(Live, "enka", left="見て\n"), ["エンカ", "演歌"])
}
