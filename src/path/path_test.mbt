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
  inspect(marked("foo.tar.gz"), content="^^^^^^^^^^")
  // 変換結果で決める `.`
  inspect(marked("kyou/asita.go"), content="..........^..")
  inspect(marked("neko.jpg"), content="....^...")
  inspect(marked("desu.korekara"), content=".............")
  inspect(marked("src/app.tsukau"), content="..............")
}

///|
test "1 文字ずつ打っても、名前の終わりは変わらない" {
  let names = [
    ("src/", "app.ts"),
    ("docs/", "README.md"),
    ("", "app.ts"),
    ("", "app.TSX"),
    ("", "example.com"),
    ("", "www.example.org"),
    ("", "index.html"),
    ("", "next.json"),
    ("https://", "example.com"),
  ]
  for name in names {
    let (before, name) = name
    let name = "\{before}\{name}"
    let dot = name.to_array().search_by(c => c == '.').unwrap()
    let is_marked = (typed : String, end) => {
      @path.literals(typed.to_array())[dot:end].iter().all(is_path => is_path)
    }
    // 拡張子・TLD の途中
    for end in (name.length() - 1)..<=name.length() {
      assert_true(is_marked(name[:end].to_owned(), end))
    }
    for tail in ["wohiraku", "nonakami", "desu", "gaaru", "moyomu", "suru"] {
      for end in 0..<=tail.length() {
        let typed = "\{name}\{tail[:end]}"
        assert_true(is_marked(typed, name.length()))
        assert_eq(
          @path.name_end(typed.to_array(), name.rev_find(".").unwrap()),
          Some(name.length()),
        )
      }
    }
  }
}

///|
test "行頭の . で始まる名前" {
  inspect(marked(".github/foo"), content="^..........")
  inspect(marked(".sore,"), content="......")
}

///|
/// パスの `/` は残し、`・` は `・`、綴りからは決まらない `/` は、綴りごとの番号にする。
fn interpreted(typed : String) -> String {
  let { separators, ambiguous, } = @path.Separators::new(typed.to_array(), is_english=word => {
    word == "main"
  })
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
    ("main.go、kyou.go", "main1go、kyou。go"),
    ("GitHub.gohan", "GitHub1gohan"),
    ("neko.jpg", "neko1jpg"),
    ("kyou/asita.go", "kyou1asita。go"),
    ("server.go", "server.go"),
    ("/", "・"),
  ]
  for case in cases {
    assert_eq(interpreted(case.0), case.1)
  }
}
