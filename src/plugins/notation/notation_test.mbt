///|
/// `plugin` が、打鍵 `typed` から作ってエンジンに渡す記号列
fn preprocess(
  plugins : Array[&@plugins.Plugin],
  typed : String,
) -> String raise {
  @plugins.preprocess(plugins, typed).unwrap()
}

///|
fn latex(symbols : String) -> String raise {
  preprocess([commands()], symbols)
}

///|
fn html(symbols : String) -> String raise {
  preprocess([@notation.Html::new()], symbols)
}

///|
test "LaTeX" {
  let cases = [
    ("a\\neqb", "a≠b"),
    ("\\alpha^2_{\\beta}", "α^2_{β}"),
    ("\\mathbb{R}", "ℝ"),
    ("\\mathbb{R", "\\mathbb{R"),
    ("\\not\\in", "∉"),
    ("\\quad", "\u{2003}"),
    // 最長の綴り
    ("\\inwotukau", "∈wotukau"),
    ("\\intwotukau", "∫wotukau"),
    ("\\intoha", "∈toha"),
    ("\\left(\\right)", "\\left(\\right)"),
    // 表に無いコマンド
    ("\\n\\frac{a}{b}\\begin", "\\n\\frac{a}{b}\\begin"),
    ("\\nniha", "\\nniha"),
    ("a\\", "a\\"),
  ]
  for case in cases {
    assert_eq(latex(case.0), case.1)
  }
}

///|
test "HTML" {
  let cases = [
    ("a&ne;b", "a≠b"),
    ("&#8800;&#x2260;&#X2260;", "≠≠≠"),
    ("&&Alpha;&alpha;", "&Αα"),
    ("&nbsp;", "\u{A0}"),
    ("&ne", "&ne"),
    ("a&b;c", "a&b;c"),
    // 文字にならない番号と、英数字・制御文字
    ("&#;&#x;&#xD800;&#x110000;", "&#;&#x;&#xD800;&#x110000;"),
    ("&#99999999999999999999;", "&#99999999999999999999;"),
    ("&#97;&#10;&#128;", "&#97;&#10;&#128;"),
  ]
  for case in cases {
    assert_eq(html(case.0), case.1)
  }
}

///|
fn commands() -> @notation.Commands {
  @notation.Commands::new(emoji=() => {
    [
      ("E", ["essax"], []),
      ("A", ["alto-sax"], []),
      ("🎵", ["note"], ["saxes"]),
      ("🎼", ["score"], ["sax"]),
      ("🎷", ["saxophone", "saxophonist"], ["sax"]),
      ("🍕", ["pizza"], []),
      ("🕷", ["spider"], []),
      ("絵", ["alpha", "picture"], []),
      ("📷", ["camera"], []),
    ].map(entry => {
      let (text, names, keywords) = entry
      @notation.Emoji::{ text, names, keywords, }
    })
  })
}

///|
/// エンジンに渡した記号列と、`文字列/説明` の形の候補と予測
fn convert(
  purpose : @plugins.Purpose,
  typed : String,
) -> (Array[String], Array[String]) raise {
  let calls = []
  let { candidates, suggestions, symbols, .. } = @plugins.Plugin::on_convert(
    commands(),
    { left: "", symbols: @plugins.typed_symbols(typed), purpose, },
    next=request => {
      let text = request.symbols.map(s => s.text).join("")
      calls.push(text)
      let rest = if purpose is Candidates { ["2\{text}"] } else { [] }
      {
        symbols: request.symbols,
        candidates: @engine.Candidates::plain("<\{text}>", rest),
        suggestions: [],
        ends: [],
      }
    },
  )
  assert_eq(symbols.map(s => s.typed).join(""), typed)
  let texts = [candidates.first, ..candidates.rest, ..suggestions].map(c => {
    "\{c.text}\{c.description.map_or("", name => "/\{name}")}"
  })
  (calls, texts)
}

///|
test "綴りの続きを予測する。`\\` の前だけを 1 回変換する" {
  // 綴りの前方一致・キーワードの完全一致・前方一致・語の前方一致・部分一致
  assert_eq(
    convert(Live, "\\sax"),
    (
      [],
      [
        "\\sax", "🎷/\\saxophone", "🎼/\\score", "🎵/\\note", "A/\\alto-sax",
        "E/\\essax",
      ],
    ),
  )
  assert_eq(
    convert(Live, "ka\\sax"),
    (
      ["ka"],
      [
        "<ka>\\sax", "<ka>🎷/\\saxophone", "<ka>🎼/\\score", "<ka>🎵/\\note",
        "<ka>A/\\alto-sax", "<ka>E/\\essax",
      ],
    ),
  )
  assert_eq(
    convert(Candidates, "ka\\sax"),
    (
      ["ka"],
      [
        "<ka>🎷/\\saxophone", "<ka>🎼/\\score", "<ka>🎵/\\note", "<ka>A/\\alto-sax",
        "<ka>E/\\essax", "<ka>\\sax", "2ka\\sax",
      ],
    ),
  )
}

///|
test "予測は、完全一致を先頭にし、同じ綴りなら LaTeX を優先する" {
  assert_eq(convert(Live, "ka\\alpha").1, [
    "<ka>α", "<ka>α/\\alpha", "<ka>絵/\\picture",
  ])
  assert_eq(convert(Live, "\\alp").1[:2].to_owned(), ["\\alp", "α/\\alpha"])
  assert_eq(convert(Candidates, "ka\\alpha").1, [
    "<ka>α/\\alpha", "<ka>絵/\\picture", "2kaα",
  ])
}

///|
test "短いコマンドの後ろに続く打鍵は、綴りの途中とみなせるときだけ、そのまま表示する" {
  assert_eq(convert(Live, "\\piz"), ([], ["\\piz", "🍕/\\pizza"]))
  assert_eq(convert(Live, "\\pide"), (["πde"], ["<πde>", "🕷/\\spider"]))
  assert_eq(convert(Candidates, "\\pide").1, [
    "<πde>", "🕷/\\spider", "2πde",
  ])
}

///|
test "予測しない打鍵" {
  for
    typed in [
      "\\", "\\sax ", "\\sax1", "\\saxka", "sax", "\\inwo", "\\intertex", "C:\\Users\\sax",
    ] {
    assert_eq(convert(Live, typed).1.length(), 1)
  }
}

///|
test "絵文字の英語名" {
  assert_eq(latex("\\saxophonewohuku"), "🎷wohuku")
  assert_eq(latex("C:\\camera\\camera"), "C:\\camera\\camera")
  assert_eq(latex("C:\\alpha"), "C:α")
}

///|
test "区切りは、綴りの途中なら 1 文字ずつ、終わっていれば 1 つにする" {
  let ends = typed => {
    let { ends, .. } = @plugins.Plugin::on_convert(
      commands(),
      { left: "", symbols: @plugins.typed_symbols(typed), purpose: Live, },
      next=request => {
        symbols: request.symbols,
        candidates: @engine.Candidates::plain("", []),
        suggestions: [],
        ends: [2],
      },
    )
    ends
  }
  assert_eq(ends("ka\\sax"), [2, 3, 4, 5, 6])
  assert_eq(ends("ka\\alpha"), [2, 8])
}

///|
test "予測は件数で切らない" {
  let commands = @notation.Commands::new(emoji=() => {
    Array::makei(12, i => {
      @notation.Emoji::{
        text: "E\{i}",
        names: ["many\{i}"],
        keywords: [],
      }
    })
  })
  let { suggestions, .. } = @plugins.Plugin::on_convert(
    commands,
    { left: "", symbols: @plugins.typed_symbols("\\many"), purpose: Live, },
    next=request => {
      symbols: request.symbols,
      candidates: @engine.Candidates::plain("", []),
      suggestions: [],
      ends: [],
    },
  )
  assert_eq(suggestions.length(), 12)
}
