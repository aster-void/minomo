///|
test "書いていない項目は既定の値にする" {
  let default = @config.Config::default()
  assert_eq(@config.Config::parse(""), default)
  assert_eq(
    @config.Config::parse(
      (
        #|engine = "plain-zenz"
        #|record = "/tmp/typos.jsonl"
        #|[format]
        #|space_units = false
        #|names = false
        #|ellipsis = "…"
      ),
    ),
    {
      engine: PlainZenz,
      record: Some("/tmp/typos.jsonl"),
      format: {
        ..default.format,
        space_units: false,
        names: false,
        ellipsis: "…",
      },
    },
  )
}

///|
test "知らない項目と、型の違う値はエラーにする" {
  for
    text in [
      "engin = \"kurione\"", "engine = \"zenz\"", "record = \"typos.jsonl\"", "record = true",
      "format = 1", "[format]\nspace_unit = true", "[format]\nspace_units = 1", "[format]\nellipsis = 3",
      "engine =",
    ] {
    try @config.Config::parse(text) catch {
      _ => ()
    } noraise {
      _ => fail("エラーにならない: \{text}")
    }
  }
}
