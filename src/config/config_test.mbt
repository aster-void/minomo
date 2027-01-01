///|
test "書いていない項目は既定の値にする" {
  let default = @config.Config::default()
  assert_eq(@config.Config::parse(""), (default, []))
  assert_eq(
    @config.Config::parse(
      (
        #|record = "/tmp/typos.jsonl"
        #|[format]
        #|space_units = false
        #|names = false
        #|ellipsis = "…"
      ),
    ),
    (
      {
        record: Some("/tmp/typos.jsonl"),
        format: {
          ..default.format,
          space_units: false,
          names: false,
          ellipsis: "…",
        },
      },
      [],
    ),
  )
}

///|
test "知らない項目と、型の違う値は既定の値にし、理由を返す" {
  let default = @config.Config::default()
  let cases = [
    ("recod = \"/tmp/typos.jsonl\"", "知らない項目: recod"),
    ("record = \"typos.jsonl\"", "record は絶対パス"),
    ("record = true", "record は絶対パス"),
    ("format = 1", "format はテーブル"),
    ("[format]\nspace_unit = true", "知らない項目: format.space_unit"),
    ("[format]\nspace_units = 1", "format.space_units は true か false"),
    ("[format]\nellipsis = 3", "format.ellipsis は文字列"),
  ]
  for case in cases {
    assert_eq(@config.Config::parse(case.0), (default, [case.1]))
  }
  let (config, errors) = @config.Config::parse("record =")
  assert_eq(config, default)
  assert_eq(errors.length(), 1)
}

///|
test "誤りのある項目があっても、ほかの項目は使う" {
  let { format, .. } = @config.Config::default()
  assert_eq(
    @config.Config::parse(
      (
        #|engine = "zenz"
        #|[format]
        #|space_units = 1
        #|names = false
      ),
    ),
    (
      { record: None, format: { ..format, names: false, }, },
      ["知らない項目: engine", "format.space_units は true か false"],
    ),
  )
}
