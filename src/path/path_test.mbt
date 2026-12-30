///|
/// パスとみなす記号の位置を `^` で示す。
fn marked(typed : String) -> String {
  @path.literals(typed.to_array()).map(is_path => {
    if is_path {
      '^'
    } else {
      '.'
    }
  })
  |> String::from_array
}

///|
test "拡張子で終わる綴りは、拡張子までがパス" {
  inspect(marked("src/app.tswohiraku"), content="^^^^^^^^^^........")
  inspect(marked("kyou,a/b.d.ts."), content=".....^^^^^^^^.")
  // `/` が無い綴りと、ローマ字とも読める綴り
  inspect(marked("app.ts"), content="......")
  inspect(marked("kyou/asita.go"), content=".............")
  inspect(marked("src/app.tsukau"), content="..............")
}

///|
test "行頭の . で始まる名前" {
  inspect(marked(".github/foo"), content="^..........")
  inspect(marked(".sore,"), content="......")
}

///|
/// パスの `/` は残し、`・` は `・`、綴りからは決まらない `/` は、綴りごとの番号にする。
fn interpreted(typed : String) -> String {
  let { separators, ambiguous, } = @path.Slashes::new(typed.to_array())
  let chars = @path.separate(typed.to_array(), separators)
  for i, slashes in ambiguous {
    for at in slashes {
      chars[at] = (i + '1'.to_int()).unsafe_to_char()
    }
  }
  String::from_array(chars)
}

///|
test "`/` の解釈" {
  let cases = [
    ("src/app.ts", "src/app.ts"),
    ("./src/app", "./src/app"),
    ("https://example.com/a", "https://example.com/a"),
    ("12/31", "12/31"),
    ("origin/main、a/b/c", "origin1main、a2b2c"),
    ("今日/明日", "今日・明日"),
    ("/", "・"),
  ]
  for case in cases {
    assert_eq(interpreted(case.0), case.1)
  }
}
